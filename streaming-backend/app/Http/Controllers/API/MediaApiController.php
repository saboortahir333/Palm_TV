<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Jobs\ProcessPlaybackEventsJob;
use App\Models\Banner;
use App\Models\Category;
use App\Models\Episode;
use App\Models\Favorite;
use App\Models\LiveChannel;
use App\Models\PlaybackEvent;
use App\Models\UserDownload;
use App\Models\Video;
use App\Models\WatchHistory;
use App\Services\CatalogCache;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Schema;

class MediaApiController extends Controller
{
    /** Caps a runaway client and keeps the sync payload bounded. */
    private const MAX_DOWNLOADS_PER_USER = 500;

    /**
     * Discovery + Play orchestration payload for the home screen.
     * Shared catalog is cached; personalized rows are computed per user (Hystrix-style fallbacks).
     */
    public function getHomeFeed(): JsonResponse
    {
        try {
            $user = auth('sanctum')->user();

            try {
                $catalog = Cache::remember(
                    CatalogCache::HOME_GUEST_KEY,
                    CatalogCache::HOME_TTL_SECONDS,
                    fn () => $this->buildGuestCatalog()
                );
            } catch (\Throwable $e) {
                // CACHE_STORE=database without a cache table (or bad cache) must not break home
                \Log::warning('Home catalog cache failed; building live', [
                    'error' => $e->getMessage(),
                ]);
                $catalog = $this->buildGuestCatalog();
            }

            if (!is_array($catalog)) {
                $catalog = $this->buildGuestCatalog();
            }

            $featured = collect($catalog['featured_videos'] ?? [])
                ->map(fn ($v) => $this->sanitizeVideoPayload($v, $user, discovery: true));

            $categories = collect($catalog['categories'] ?? [])->map(function ($category) use ($user) {
                $videos = collect($category['videos'] ?? [])
                    ->map(fn ($v) => $this->sanitizeVideoPayload($v, $user, discovery: true))
                    ->values()
                    ->all();
                $category['videos'] = $videos;

                return $category;
            });

            $trending = collect($catalog['trending'] ?? [])
                ->map(fn ($v) => $this->sanitizeVideoPayload($v, $user, discovery: true));

            // Fallback: if trending empty, use featured (circuit-breaker style)
            if ($trending->isEmpty()) {
                $trending = $featured->take(10);
            }

            $continueWatching = [];
            $recommended = $trending->take(10)->values();

            if ($user) {
                try {
                    $continueWatching = $this->buildContinueWatching($user->id, $user);
                    $recommended = $this->buildRecommended($user->id, $user, $trending);
                } catch (\Throwable) {
                    // Personalized discovery failed → keep trending / featured
                }
            }

            return response()->json([
                'success' => true,
                'data' => [
                    'featured_videos' => $featured->values(),
                    'categories' => $categories->values(),
                    'trending' => $trending->take(10)->values(),
                    'continue_watching' => $continueWatching,
                    'recommended' => collect($recommended)->values(),
                    'live_channels' => $this->buildLiveRow(),
                ],
            ]);
        } catch (\Throwable $e) {
            \Log::error('getHomeFeed failed', [
                'error' => $e->getMessage(),
                'file' => $e->getFile(),
                'line' => $e->getLine(),
            ]);

            return response()->json([
                'success' => false,
                'message' => 'Unable to load home feed right now.',
            ], 500);
        }
    }

    /**
     * Play API: video metadata + priority-ordered streams (control plane only — no bytes).
     */
    public function getVideoDetails(string|int $id): JsonResponse
    {
        $user = auth('sanctum')->user();

        $payload = Cache::remember(
            CatalogCache::videoKey($id),
            CatalogCache::VIDEO_TTL_SECONDS,
            function () use ($id) {
                $video = Video::with(['streams', 'episodes', 'category'])->find($id);
                if (!$video) {
                    return null;
                }

                return $video->toArray();
            }
        );

        if (!$payload) {
            return response()->json([
                'success' => false,
                'message' => 'Video asset not found',
            ], 404);
        }

        $resume = null;
        if ($user) {
            $history = WatchHistory::where('user_id', $user->id)
                ->where('video_id', $id)
                ->first();
            $resume = $history?->position_seconds;
        }

        $data = $this->sanitizeVideoPayload($payload, $user);
        if (is_array($data)) {
            $data['resume_position_seconds'] = $resume;
        } elseif (is_object($data)) {
            $data->resume_position_seconds = $resume;
        }

        return response()->json([
            'success' => true,
            'data' => $data,
        ]);
    }

    public function getBanners(): JsonResponse
    {
        $banners = Cache::remember(
            CatalogCache::BANNERS_KEY,
            CatalogCache::BANNERS_TTL_SECONDS,
            fn () => Banner::where('active', true)->orderBy('id')->get()->toArray()
        );

        return response()->json([
            'success' => true,
            'data' => $banners,
        ]);
    }

    public function getCategoryVideos(string $slug, Request $request): JsonResponse
    {
        $user = auth('sanctum')->user();
        $page = max(1, (int) $request->input('page', 1));
        $perPage = min(50, max(1, (int) $request->input('per_page', 30)));
        $cacheKey = CatalogCache::categoryKey($slug) . ":p{$page}:n{$perPage}";

        $payload = Cache::remember($cacheKey, CatalogCache::HOME_TTL_SECONDS, function () use ($slug, $page, $perPage) {
            $category = Category::where('name', 'like', "%{$slug}%")->first();
            if (!$category) {
                return ['videos' => [], 'meta' => ['page' => $page, 'per_page' => $perPage, 'total' => 0, 'has_more' => false]];
            }

            $query = Video::where('category_id', $category->id)
                ->where('is_active', true)
                ->latest();

            $total = (clone $query)->count();
            $videos = $query
                ->skip(($page - 1) * $perPage)
                ->take($perPage)
                ->get($this->discoveryColumns())
                ->map(fn (Video $v) => $this->toDiscoveryArray($v))
                ->all();

            return [
                'videos' => $videos,
                'meta' => [
                    'page' => $page,
                    'per_page' => $perPage,
                    'total' => $total,
                    'has_more' => ($page * $perPage) < $total,
                ],
            ];
        });

        $videos = collect($payload['videos'] ?? [])
            ->map(fn ($v) => $this->sanitizeVideoPayload($v, $user, discovery: true))
            ->values();

        return response()->json([
            'success' => true,
            'data' => $videos,
            'meta' => $payload['meta'] ?? null,
        ]);
    }

    /**
     * Discovery search: MySQL FULLTEXT when available, LIKE fallback otherwise.
     */
    public function search(Request $request): JsonResponse
    {
        $query = trim((string) $request->input('q', ''));
        $user = auth('sanctum')->user();

        if ($query === '') {
            return response()->json([
                'success' => true,
                'data' => [
                    'videos' => [],
                    'live_channels' => [],
                ],
            ]);
        }

        $cacheKey = CatalogCache::searchKey($query);

        $videos = Cache::remember($cacheKey, CatalogCache::SEARCH_TTL_SECONDS, function () use ($query) {
            $builder = Video::query()->where('is_active', true);

            $driver = Schema::getConnection()->getDriverName();
            if ($driver === 'mysql' && mb_strlen($query) >= 2) {
                try {
                    $builder->whereRaw(
                        'MATCH(title, description) AGAINST(? IN BOOLEAN MODE)',
                        [$this->toBooleanFulltext($query)]
                    );
                } catch (\Throwable) {
                    $builder->where(function ($q) use ($query) {
                        $q->where('title', 'like', "%{$query}%")
                            ->orWhere('description', 'like', "%{$query}%");
                    });
                }
            } else {
                $builder->where(function ($q) use ($query) {
                    $q->where('title', 'like', "%{$query}%")
                        ->orWhere('description', 'like', "%{$query}%");
                });
            }

            return $builder->limit(40)->get($this->discoveryColumns())
                ->map(fn (Video $v) => $this->toDiscoveryArray($v))
                ->all();
        });

        $liveChannels = LiveChannel::query()
            ->active()
            ->where(function ($q) use ($query) {
                $q->where('name', 'like', "%{$query}%")
                    ->orWhere('slug', 'like', "%{$query}%")
                    ->orWhere('category', 'like', "%{$query}%")
                    ->orWhere('description', 'like', "%{$query}%");
            })
            ->orderByDesc('is_featured')
            ->orderBy('name')
            ->limit(20)
            ->get()
            ->map(fn (LiveChannel $channel) => $channel->toListingArray())
            ->values()
            ->all();

        // Optional: log search for analytics (fire-and-forget style)
        if ($user && mb_strlen($query) >= 2) {
            try {
                PlaybackEvent::create([
                    'user_id' => $user->id,
                    'video_id' => null,
                    'event_type' => 'search_query',
                    'meta' => ['q' => mb_substr($query, 0, 120)],
                ]);
            } catch (\Throwable) {
                //
            }
        }

        $videos = collect($videos)
            ->map(fn ($v) => $this->sanitizeVideoPayload($v, $user, discovery: true))
            ->values();

        return response()->json([
            'success' => true,
            'data' => [
                'videos' => $videos,
                'live_channels' => $liveChannels,
            ],
        ]);
    }

    public function getFavorites(Request $request): JsonResponse
    {
        // Lean list payload for profile / My List — no streams (those are for play only).
        $favorites = Favorite::where('user_id', $request->user()->id)
            ->with([
                'video' => function ($q) {
                    $q->select([
                        'id',
                        'title',
                        'description',
                        'thumbnail_path',
                        'video_url',
                        'video_type',
                        'duration',
                        'category_id',
                        'is_premium',
                        'is_featured',
                        'is_active',
                    ]);
                },
                'liveChannel',
            ])
            ->latest()
            ->limit(100)
            ->get(['id', 'user_id', 'video_id', 'live_channel_id', 'created_at', 'updated_at']);

        $user = $request->user();
        $data = $favorites->map(function ($fav) use ($user) {
            $video = $fav->video;
            if ($video) {
                $video = $this->sanitizeVideo($video, $user);
            }

            $liveChannel = $fav->liveChannel;
            $livePayload = $liveChannel && $liveChannel->is_active
                ? $liveChannel->toListingArray()
                : null;

            return [
                'id' => $fav->id,
                'user_id' => $fav->user_id,
                'video_id' => $fav->video_id,
                'live_channel_id' => $fav->live_channel_id,
                'created_at' => $fav->created_at,
                'updated_at' => $fav->updated_at,
                'video' => $video,
                'live_channel' => $livePayload,
            ];
        })->values();

        return response()->json(['success' => true, 'data' => $data]);
    }

    public function toggleFavorite(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'video_id' => 'nullable|integer|exists:videos,id',
            'live_channel_id' => 'nullable|integer|exists:live_channels,id',
        ]);

        $videoId = isset($validated['video_id']) ? (int) $validated['video_id'] : null;
        $liveChannelId = isset($validated['live_channel_id'])
            ? (int) $validated['live_channel_id']
            : null;

        if (($videoId === null && $liveChannelId === null)
            || ($videoId !== null && $liveChannelId !== null)
        ) {
            return response()->json([
                'success' => false,
                'message' => 'Provide exactly one of video_id or live_channel_id.',
            ], 422);
        }

        $userId = $request->user()->id;

        if ($liveChannelId !== null) {
            $favorite = Favorite::where('user_id', $userId)
                ->where('live_channel_id', $liveChannelId)
                ->first();

            if ($favorite) {
                $favorite->delete();

                return response()->json([
                    'success' => true,
                    'message' => 'Removed from favorites',
                    'is_favorite' => false,
                ]);
            }

            Favorite::create([
                'user_id' => $userId,
                'live_channel_id' => $liveChannelId,
                'video_id' => null,
            ]);

            return response()->json([
                'success' => true,
                'message' => 'Added to favorites',
                'is_favorite' => true,
            ]);
        }

        $favorite = Favorite::where('user_id', $userId)
            ->where('video_id', $videoId)
            ->first();

        if ($favorite) {
            $favorite->delete();

            return response()->json([
                'success' => true,
                'message' => 'Removed from favorites',
                'is_favorite' => false,
            ]);
        }

        Favorite::create([
            'user_id' => $userId,
            'video_id' => $videoId,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Added to favorites',
            'is_favorite' => true,
        ]);
    }

    /**
     * Downloads registry. The media itself lives on the device — this only
     * records which titles an account has taken offline, so the library
     * survives a reinstall and shows up on the user's other devices.
     */
    public function getDownloads(Request $request): JsonResponse
    {
        $user = $request->user();

        $downloads = UserDownload::where('user_id', $user->id)
            ->with(['video' => function ($q) {
                $q->select([
                    'id',
                    'title',
                    'description',
                    'thumbnail_path',
                    'video_url',
                    'video_type',
                    'duration',
                    'category_id',
                    'is_premium',
                    'is_featured',
                    'is_active',
                ]);
            }])
            ->latest('updated_at')
            ->limit(self::MAX_DOWNLOADS_PER_USER)
            ->get(['id', 'user_id', 'video_id', 'created_at', 'updated_at']);

        $data = $downloads->map(function ($row) use ($user) {
            $video = $row->video;
            if ($video) {
                $video = $this->sanitizeVideo($video, $user);
            }

            return [
                'id' => $row->id,
                'user_id' => $row->user_id,
                'video_id' => $row->video_id,
                'created_at' => optional($row->created_at)?->toIso8601String(),
                'updated_at' => optional($row->updated_at)?->toIso8601String(),
                'video' => $video,
            ];
        })->filter(function ($row) {
            // A title pulled from the catalog should stop syncing to devices.
            return !empty($row['video']);
        })->values();

        return response()->json(['success' => true, 'data' => $data]);
    }

    public function registerDownload(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'video_id' => 'required|integer|exists:videos,id',
        ]);

        $userId = $request->user()->id;
        $videoId = (int) $validated['video_id'];

        $existing = UserDownload::where('user_id', $userId)
            ->where('video_id', $videoId)
            ->first();

        if ($existing) {
            $existing->touch();

            return response()->json(['success' => true, 'data' => $existing]);
        }

        $count = UserDownload::where('user_id', $userId)->count();
        if ($count >= self::MAX_DOWNLOADS_PER_USER) {
            return response()->json([
                'success' => false,
                'message' => 'Download limit reached. Remove a title before adding another.',
            ], 422);
        }

        $download = UserDownload::create([
            'user_id' => $userId,
            'video_id' => $videoId,
        ]);

        return response()->json(['success' => true, 'data' => $download]);
    }

    public function unregisterDownload(Request $request, int $videoId): JsonResponse
    {
        UserDownload::where('user_id', $request->user()->id)
            ->where('video_id', $videoId)
            ->delete();

        // Idempotent: removing a title that is already gone is a success, so a
        // retried delete from a device that was offline does not fail.
        return response()->json(['success' => true, 'message' => 'Removed from downloads']);
    }

    public function getWatchHistory(Request $request): JsonResponse
    {
        $user = $request->user();

        // Stale rows are pruned by `palm:prune-watch-history` (scheduled) — not on every GET.

        $historyQuery = WatchHistory::where('user_id', $user->id)
            ->where('updated_at', '>=', now()->subDay())
            ->with(['video' => function ($q) {
                $q->select($this->discoveryColumns());
            }]);

        if (Schema::hasColumn('watch_histories', 'episode_id')) {
            $historyQuery->with(['episode' => function ($q) {
                $q->select([
                    'id',
                    'video_id',
                    'season_number',
                    'episode_number',
                    'title',
                    'description',
                    'duration',
                    'thumbnail_path',
                    'video_url',
                ]);
            }]);
        }

        $history = $historyQuery
            ->latest('updated_at')
            ->limit(50)
            ->get();

        $data = $history->map(function ($row) use ($user) {
            $video = $row->video;
            if ($video) {
                $video = $this->sanitizeVideo($video, $user);
            }

            $episodeId = (int) ($row->episode_id ?? 0);
            $episode = null;
            if ($episodeId > 0 && $row->relationLoaded('episode') && $row->episode) {
                $ep = $row->episode;
                $episode = [
                    'id' => $ep->id,
                    'video_id' => $ep->video_id,
                    'season_number' => $ep->season_number,
                    'episode_number' => $ep->episode_number,
                    'title' => $ep->title,
                    'description' => $ep->description,
                    'duration' => $ep->duration,
                    'thumbnail_path' => $ep->thumbnail_path,
                    'thumbnail_url' => $ep->thumbnail_path,
                ];
            }

            // Build a display-friendly video payload for the app list.
            $displayVideo = null;
            if ($video) {
                $videoArr = $video instanceof Video ? $video->toArray() : (array) $video;
                if ($episode) {
                    $seriesTitle = $videoArr['title'] ?? 'Series';
                    $videoArr['title'] = sprintf(
                        '%s — S%d:E%d %s',
                        $seriesTitle,
                        (int) $episode['season_number'],
                        (int) $episode['episode_number'],
                        $episode['title'] ?? 'Episode'
                    );
                    if (!empty($episode['duration'])) {
                        $videoArr['duration'] = $episode['duration'];
                    }
                    if (!empty($episode['thumbnail_path']) || !empty($episode['thumbnail_url'])) {
                        $videoArr['thumbnail_path'] = $episode['thumbnail_url'] ?? $episode['thumbnail_path'];
                    }
                    $videoArr['video_type'] = 'episode';
                }
                $displayVideo = $videoArr;
            }

            return [
                'id' => $row->id,
                'user_id' => $row->user_id,
                'video_id' => $row->video_id,
                'episode_id' => $episodeId > 0 ? $episodeId : null,
                'position_seconds' => $row->position_seconds ?? 0,
                'updated_at' => optional($row->updated_at)?->toIso8601String(),
                'created_at' => optional($row->created_at)?->toIso8601String(),
                'episode' => $episode,
                'video' => $displayVideo,
            ];
        })->filter(function ($row) {
            return !empty($row['video']);
        })->values();

        return response()->json(['success' => true, 'data' => $data]);
    }

    public function updateWatchHistory(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'video_id' => 'required|integer|exists:videos,id',
            'episode_id' => 'nullable|integer|exists:episodes,id',
            'position_seconds' => 'sometimes|integer|min:0',
        ]);

        $userId = $request->user()->id;
        $videoId = (int) $validated['video_id'];
        $episodeId = (int) ($validated['episode_id'] ?? 0);
        $position = (int) ($validated['position_seconds'] ?? 0);

        if ($episodeId > 0) {
            $belongs = Episode::where('id', $episodeId)
                ->where('video_id', $videoId)
                ->exists();
            if (!$belongs) {
                return response()->json([
                    'success' => false,
                    'message' => 'Episode does not belong to this series.',
                ], 422);
            }
        }

        // Stale rows are pruned by scheduled command — not on every write.

        $keys = [
            'user_id' => $userId,
            'video_id' => $videoId,
        ];
        $values = [
            'position_seconds' => max(0, $position),
        ];

        if (Schema::hasColumn('watch_histories', 'episode_id')) {
            $keys['episode_id'] = $episodeId; // 0 for movies
            $values['episode_id'] = $episodeId;
        }

        $history = WatchHistory::updateOrCreate($keys, $values);
        $history->touch();

        return response()->json(['success' => true, 'data' => $history]);
    }

    /**
     * Lightweight event bus endpoint (Kafka substitute).
     * Accepts a single event or { events: [...] } batch.
     */
    public function recordPlaybackEvents(Request $request): JsonResponse
    {
        $user = $request->user();
        $raw = $request->input('events');
        $batch = is_array($raw) ? $raw : [$request->all()];
        $events = array_values(array_filter(
            array_slice($batch, 0, 50),
            fn ($item) => is_array($item)
        ));

        ProcessPlaybackEventsJob::dispatchAfterResponse($user?->id, $events);

        return response()->json([
            'success' => true,
            'data' => [
                'queued' => count($events),
                'async' => true,
            ],
        ]);
    }

    /** More-like-this: same category, excluding current (and optionally watched). */
    public function moreLikeThis(string|int $id): JsonResponse
    {
        $user = auth('sanctum')->user();
        $video = Video::find($id);

        if (!$video) {
            return response()->json(['success' => false, 'message' => 'Video not found'], 404);
        }

        $relatedQuery = Video::where('is_active', true)
            ->where('id', '!=', $video->id);

        if ($video->category_id) {
            $relatedQuery->where('category_id', $video->category_id);
        }

        if (Schema::hasColumn('videos', 'trending_score')) {
            $relatedQuery->orderByDesc('trending_score');
        }
        if (Schema::hasColumn('videos', 'play_count')) {
            $relatedQuery->orderByDesc('play_count');
        }

        $related = $relatedQuery->limit(12)->get($this->discoveryColumns());

        // Fallback to trending globally
        if ($related->isEmpty()) {
            $fallback = Video::where('is_active', true)
                ->where('id', '!=', $video->id);
            if (Schema::hasColumn('videos', 'trending_score')) {
                $fallback->orderByDesc('trending_score');
            }
            $related = $fallback->orderByDesc('is_featured')->limit(12)->get($this->discoveryColumns());
        }

        $related = $related
            ->map(fn (Video $v) => $this->sanitizeVideoPayload($this->toDiscoveryArray($v), $user, discovery: true))
            ->values();

        return response()->json(['success' => true, 'data' => $related]);
    }

    // ── Private helpers ──────────────────────────────────────────────────────

    /**
     * Live TV row for the home screen. Listing rows only — playback
     * descriptors come from /v1/live/channels/{slug}. A live outage must never
     * take the home feed down with it.
     *
     * @return array<int, array<string, mixed>>
     */
    private function buildLiveRow(): array
    {
        try {
            return Cache::remember(
                CatalogCache::LIVE_HOME_ROW_KEY,
                CatalogCache::LIVE_TTL_SECONDS,
                fn () => LiveChannel::query()
                    ->active()
                    ->orderByDesc('is_featured')
                    ->orderBy('name')
                    ->limit(20)
                    ->get()
                    ->map(fn (LiveChannel $channel) => $channel->toListingArray())
                    ->all()
            );
        } catch (\Throwable $e) {
            \Log::warning('Live row unavailable for home feed', [
                'error' => $e->getMessage(),
            ]);

            return [];
        }
    }

    private function buildGuestCatalog(): array
    {
        $cols = $this->discoveryColumns();

        $featured = Video::where('is_active', true)
            ->where('is_featured', true)
            ->latest()
            ->limit(20)
            ->get($cols)
            ->map(fn (Video $v) => $this->toDiscoveryArray($v));

        $categories = Category::with(['videos' => function ($query) use ($cols) {
            $query->where('is_active', true)
                ->latest()
                ->limit(30)
                ->select($cols);
        }])->get()->map(function ($category) {
            $arr = $category->toArray();
            $arr['videos'] = collect($category->videos)
                ->map(fn (Video $v) => $this->toDiscoveryArray($v))
                ->all();

            return $arr;
        });

        $trendingQuery = Video::where('is_active', true);

        if (Schema::hasColumn('videos', 'trending_score')) {
            $trendingQuery->orderByDesc('trending_score');
        }
        if (Schema::hasColumn('videos', 'play_count')) {
            $trendingQuery->orderByDesc('play_count');
        }

        $trending = $trendingQuery
            ->orderByDesc('is_featured')
            ->limit(10)
            ->get($cols)
            ->map(fn (Video $v) => $this->toDiscoveryArray($v));

        if ($trending->isEmpty()) {
            $trending = $featured->take(10);
        }

        return [
            'featured_videos' => $featured->values()->all(),
            'categories' => $categories->values()->all(),
            'trending' => $trending->values()->all(),
        ];
    }

    private function buildContinueWatching(int $userId, $user): array
    {
        return WatchHistory::where('user_id', $userId)
            ->where('position_seconds', '>', 15)
            ->with(['video' => function ($q) {
                $q->select($this->discoveryColumns());
            }])
            ->latest('updated_at')
            ->limit(15)
            ->get()
            ->filter(fn ($h) => $h->video && $h->video->is_active)
            ->map(function ($h) use ($user) {
                $arr = $this->sanitizeVideoPayload(
                    $this->toDiscoveryArray($h->video),
                    $user,
                    discovery: true
                );
                $arr['resume_position_seconds'] = $h->position_seconds;

                return $arr;
            })
            ->values()
            ->all();
    }

    private function buildRecommended(int $userId, $user, $trendingFallback)
    {
        $watchedCategoryIds = WatchHistory::where('user_id', $userId)
            ->join('videos', 'videos.id', '=', 'watch_histories.video_id')
            ->whereNotNull('videos.category_id')
            ->orderByDesc('watch_histories.updated_at')
            ->limit(50)
            ->pluck('videos.category_id')
            ->filter()
            ->countBy()
            ->sortDesc()
            ->keys()
            ->take(3);

        $watchedIds = WatchHistory::where('user_id', $userId)->pluck('video_id');

        if ($watchedCategoryIds->isEmpty()) {
            return $trendingFallback->take(10);
        }

        $recommended = Video::where('is_active', true)
            ->whereIn('category_id', $watchedCategoryIds->all())
            ->when($watchedIds->isNotEmpty(), fn ($q) => $q->whereNotIn('id', $watchedIds));

        if (Schema::hasColumn('videos', 'trending_score')) {
            $recommended->orderByDesc('trending_score');
        }
        if (Schema::hasColumn('videos', 'play_count')) {
            $recommended->orderByDesc('play_count');
        }

        $recommended = $recommended->limit(10)->get($this->discoveryColumns())
            ->map(fn (Video $v) => $this->sanitizeVideoPayload(
                $this->toDiscoveryArray($v),
                $user,
                discovery: true
            ));

        if ($recommended->isEmpty()) {
            return $trendingFallback->take(10);
        }

        return $recommended;
    }

    private function toBooleanFulltext(string $query): string
    {
        $terms = preg_split('/\s+/', $query, -1, PREG_SPLIT_NO_EMPTY) ?: [];
        $parts = [];
        foreach ($terms as $term) {
            $clean = preg_replace('/[^\p{L}\p{N}_-]+/u', '', $term);
            if ($clean === null || $clean === '') {
                continue;
            }
            $parts[] = '+' . $clean . '*';
        }

        return $parts !== [] ? implode(' ', $parts) : $query;
    }

    /** Columns for home / search / category cards (no streams/episodes joins). */
    private function discoveryColumns(): array
    {
        $cols = [
            'id',
            'title',
            'description',
            'thumbnail_path',
            'video_url',
            'video_type',
            'duration',
            'category_id',
            'is_premium',
            'is_featured',
            'is_active',
        ];
        if (Schema::hasColumn('videos', 'play_count')) {
            $cols[] = 'play_count';
        }
        if (Schema::hasColumn('videos', 'trending_score')) {
            $cols[] = 'trending_score';
        }

        return $cols;
    }

    private function toDiscoveryArray(Video $video): array
    {
        $arr = $video->only($this->discoveryColumns());
        $arr['streams'] = [];
        $arr['episodes'] = [];
        $arr['playable_url'] = $video->video_url;

        return $arr;
    }

    /**
     * @param  \App\Models\Video|array  $video
     * @return \App\Models\Video|array
     */
    private function sanitizeVideoPayload($video, $user, bool $discovery = false)
    {
        if ($video instanceof Video) {
            return $this->sanitizeVideo($video, $user);
        }

        if (!is_array($video)) {
            return $video;
        }

        if ($discovery) {
            $video['streams'] = [];
            $video['episodes'] = [];
        }

        $isPremium = (bool) ($video['is_premium'] ?? false);
        if ($isPremium && (!$user || !$user->isPremium())) {
            $video['video_url'] = null;
            $video['playable_url'] = null;
            $video['streams'] = [];
            $video['is_locked'] = true;
        } elseif (!$discovery) {
            $video['streams'] = $this->normalizeStreamList($video['streams'] ?? []);
        }

        return $video;
    }

    private function sanitizeVideo($video, $user)
    {
        if ($video && $video->is_premium) {
            if (!$user || !$user->isPremium()) {
                $video->video_url = null;
                $video->setAttribute('playable_url', null);
                $video->setRelation('streams', collect());
                $video->is_locked = true;
            }
        }

        if ($video && $video->relationLoaded('streams')) {
            $video->streams->transform(function ($stream) {
                $raw = $stream->url ?? null;
                if ($raw && !str_starts_with($raw, 'http://') && !str_starts_with($raw, 'https://')) {
                    $clean = ltrim($raw, '/');
                    if (!str_starts_with($clean, 'storage/')) {
                        $clean = 'storage/' . $clean;
                    }
                    $stream->url = url($clean);
                }

                return $stream;
            });
        }

        return $video;
    }

    private function normalizeStreamList(array $streams): array
    {
        // Ensure priority order for OCA-style failover on the client
        usort($streams, function ($a, $b) {
            return ((int) ($a['priority'] ?? 99)) <=> ((int) ($b['priority'] ?? 99));
        });

        return array_map(function ($stream) {
            $raw = $stream['url'] ?? null;
            if ($raw && !str_starts_with($raw, 'http://') && !str_starts_with($raw, 'https://')) {
                $clean = ltrim($raw, '/');
                if (!str_starts_with($clean, 'storage/')) {
                    $clean = 'storage/' . $clean;
                }
                $stream['url'] = url($clean);
            }

            return $stream;
        }, $streams);
    }
}
