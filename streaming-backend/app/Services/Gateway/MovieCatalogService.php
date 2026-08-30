<?php

namespace App\Services\Gateway;

use App\Models\Banner;
use App\Models\Category;
use App\Models\LiveChannel;
use App\Models\Video;
use App\Models\WatchHistory;
use App\Jobs\PrecomputeClipsFeedJob;
use App\Services\CatalogCache;
use App\Services\Gateway\Concerns\DiscoversVideos;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Schema;

/**
 * Movie / catalog discovery — shared payloads via Redis cache-aside.
 */
class MovieCatalogService
{
    use DiscoversVideos;

    public function __construct(
        private readonly ClipsFeedService $clipsFeed,
    ) {}

    /**
     * Full home feed payload (catalog from Redis + live personalization).
     *
     * @return array{success: bool, data?: array<string, mixed>, message?: string}
     */
    public function homeFeed($user): array
    {
        try {
            try {
                $catalog = CacheAside::remember(
                    CatalogCache::HOME_GUEST_KEY,
                    CatalogCache::HOME_TTL_SECONDS,
                    fn () => $this->buildGuestCatalog()
                );
            } catch (\Throwable $e) {
                \Log::warning('Home catalog cache failed; building live', [
                    'error' => $e->getMessage(),
                ]);
                CacheAside::mark('BYPASS');
                $catalog = $this->buildGuestCatalog();
            }

            if (! is_array($catalog)) {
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

            return [
                'success' => true,
                'data' => [
                    'featured_videos' => $featured->values(),
                    'categories' => $categories->values(),
                    'trending' => $trending->take(10)->values(),
                    'continue_watching' => $continueWatching,
                    'recommended' => collect($recommended)->values(),
                    'live_channels' => $this->buildLiveRow(),
                ],
            ];
        } catch (\Throwable $e) {
            \Log::error('getHomeFeed failed', [
                'error' => $e->getMessage(),
                'file' => $e->getFile(),
                'line' => $e->getLine(),
            ]);

            return [
                'success' => false,
                'message' => 'Unable to load home feed right now.',
            ];
        }
    }

    /**
     * @return array{success: bool, data?: mixed, message?: string}
     */
    public function videoDetails(string|int $id, $user): array
    {
        $payload = CacheAside::remember(
            CatalogCache::videoKey($id),
            CatalogCache::VIDEO_TTL_SECONDS,
            function () use ($id) {
                $video = Video::with(['streams', 'episodes', 'category'])->find($id);
                if (! $video) {
                    return null;
                }

                return $video->toArray();
            }
        );

        if (! $payload) {
            return [
                'success' => false,
                'message' => 'Video asset not found',
            ];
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

        return [
            'success' => true,
            'data' => $data,
        ];
    }

    /**
     * @return array<int, array<string, mixed>>
     */
    public function banners(): array
    {
        return CacheAside::remember(
            CatalogCache::BANNERS_KEY,
            CatalogCache::BANNERS_TTL_SECONDS,
            fn () => Banner::where('active', true)->orderBy('id')->get()->toArray()
        );
    }

    /**
     * Short-form clips feed — category membership or video_type = clip.
     *
     * @return array{videos: \Illuminate\Support\Collection, meta: array|null}
     */
    public function clipsFeed(int $page, int $perPage, $user): array
    {
        $userId = $user?->id;
        $cachedIds = $this->clipsFeed->getCachedIds($userId);

        if ($cachedIds !== null) {
            return $this->hydrateClipsFromIds($cachedIds, $page, $perPage, $user);
        }

        // Warm cache asynchronously; never block the response on precompute.
        try {
            PrecomputeClipsFeedJob::dispatch($userId);
        } catch (\Throwable $e) {
            \Log::warning('Clips feed precompute dispatch failed', [
                'user_id' => $userId,
                'error' => $e->getMessage(),
            ]);
        }

        return $this->categoryVideos('clips', $page, $perPage, $user, clipMode: true);
    }

    /**
     * Hydrate a paginated clips page from pre-ranked video IDs.
     *
     * @param  list<int>  $rankedIds
     */
    private function hydrateClipsFromIds(array $rankedIds, int $page, int $perPage, $user): array
    {
        $total = count($rankedIds);
        $offset = ($page - 1) * $perPage;
        $slice = array_slice($rankedIds, $offset, $perPage);

        if ($slice === []) {
            return [
                'videos' => collect(),
                'meta' => [
                    'page' => $page,
                    'per_page' => $perPage,
                    'total' => $total,
                    'has_more' => false,
                    'source' => 'precomputed',
                ],
            ];
        }

        /** @var Collection<int, Video> $byId */
        $byId = Video::query()
            ->whereIn('id', $slice)
            ->where('is_active', true)
            ->get($this->discoveryColumns())
            ->keyBy('id');

        $videos = collect($slice)
            ->map(fn (int $id) => $byId->get($id))
            ->filter()
            ->map(function (Video $v) use ($user) {
                $row = $this->toDiscoveryArray($v);
                if (in_array($v->video_type, ['clip', 'clips'], true)) {
                    $row = $this->withClipPlayUrl($row, $v);
                }

                return $this->sanitizeVideoPayload($row, $user, discovery: true);
            })
            ->values();

        return [
            'videos' => $videos,
            'meta' => [
                'page' => $page,
                'per_page' => $perPage,
                'total' => $total,
                'has_more' => ($page * $perPage) < $total,
                'source' => 'precomputed',
            ],
        ];
    }

    public function categoryVideos(
        string $slug,
        int $page,
        int $perPage,
        $user,
        bool $clipMode = false,
    ): array {
        $normalizedSlug = strtolower(trim($slug));
        $cacheKey = CatalogCache::categoryKey($slug).":p{$page}:n{$perPage}".($clipMode ? ':clip' : '');

        $payload = CacheAside::remember($cacheKey, CatalogCache::HOME_TTL_SECONDS, function () use ($slug, $normalizedSlug, $page, $perPage, $clipMode) {
            $category = Category::query()
                ->where(function ($q) use ($slug, $normalizedSlug) {
                    $q->where('name', 'like', "%{$slug}%");
                    if (in_array($normalizedSlug, ['clip', 'clips'], true)) {
                        $q->orWhere('type', 'clip');
                    }
                })
                ->first();

            $query = Video::query()->where('is_active', true);

            if ($category) {
                $query->where('category_id', $category->id);
            } elseif ($clipMode || in_array($normalizedSlug, ['clip', 'clips'], true)) {
                $query->whereIn('video_type', ['clip', 'clips']);
            } else {
                return ['videos' => [], 'meta' => ['page' => $page, 'per_page' => $perPage, 'total' => 0, 'has_more' => false]];
            }

            $total = (clone $query)->count();

            // Clips category exists but is empty — fall back to any active clip rows.
            if ($total === 0 && ($clipMode || in_array($normalizedSlug, ['clip', 'clips'], true))) {
                $query = Video::query()
                    ->where('is_active', true)
                    ->whereIn('video_type', ['clip', 'clips']);
                $total = (clone $query)->count();
            }

            $videos = $query
                ->latest()
                ->skip(($page - 1) * $perPage)
                ->take($perPage)
                ->get($this->discoveryColumns())
                ->map(function (Video $v) use ($clipMode) {
                    $row = $this->toDiscoveryArray($v);
                    if ($clipMode || in_array($v->video_type, ['clip', 'clips'], true)) {
                        $row = $this->withClipPlayUrl($row, $v);
                    }

                    return $row;
                })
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

        return [
            'videos' => $videos,
            'meta' => $payload['meta'] ?? null,
        ];
    }

    /**
     * @return array{success: bool, data?: mixed, message?: string}
     */
    public function moreLikeThis(string|int $id, $user): array
    {
        $related = CacheAside::remember(
            CatalogCache::relatedKey($id),
            CatalogCache::RELATED_TTL_SECONDS,
            function () use ($id) {
                $video = Video::find($id);
                if (! $video) {
                    return null;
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

                $rows = $relatedQuery->limit(12)->get($this->discoveryColumns());

                if ($rows->isEmpty()) {
                    $fallback = Video::where('is_active', true)
                        ->where('id', '!=', $video->id);
                    if (Schema::hasColumn('videos', 'trending_score')) {
                        $fallback->orderByDesc('trending_score');
                    }
                    $rows = $fallback->orderByDesc('is_featured')->limit(12)->get($this->discoveryColumns());
                }

                return $rows->map(fn (Video $v) => $this->toDiscoveryArray($v))->values()->all();
            }
        );

        if ($related === null) {
            return ['success' => false, 'message' => 'Video not found'];
        }

        $related = collect($related)
            ->map(fn ($v) => $this->sanitizeVideoPayload($v, $user, discovery: true))
            ->values();

        return ['success' => true, 'data' => $related];
    }

    /**
     * @return array<int, array<string, mixed>>
     */
    private function buildLiveRow(): array
    {
        try {
            return CacheAside::remember(
                CatalogCache::LIVE_HOME_ROW_KEY,
                CatalogCache::LIVE_TTL_SECONDS,
                fn () => LiveChannel::query()
                    ->active()
                    ->hlsOnly()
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
        }])
            ->whereHas('videos', fn ($q) => $q->where('is_active', true))
            ->get()
            ->map(function ($category) {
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
}
