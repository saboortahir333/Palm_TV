<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\EpgProgram;
use App\Models\LiveChannel;
use App\Services\CatalogCache;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;

/**
 * Live TV control plane. Serves channel line-ups and playback descriptors;
 * no media bytes ever pass through Laravel.
 *
 * Channels are dual-source: `hls` rows are played by the in-app media_kit
 * player, `youtube` rows must be played by the official YouTube embedded
 * player (extracting their stream URL violates the YouTube API Terms).
 */
class LiveChannelApiController extends Controller
{
    private const MAX_CHANNELS = 200;
    private const HOME_ROW_LIMIT = 20;

    /**
     * Full line-up for the Live listing, optionally filtered by category.
     */
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'category' => ['nullable', 'string', 'max:255'],
        ]);

        $category = $validated['category'] ?? null;

        try {
            $channels = $this->cachedListing();

            if ($category !== null) {
                $needle = mb_strtolower($category);
                $channels = array_values(array_filter(
                    $channels,
                    fn (array $channel) => mb_strtolower((string) ($channel['category'] ?? '')) === $needle
                ));
            }

            return response()->json([
                'success' => true,
                'data' => [
                    'channels' => $channels,
                    'categories' => $this->categoriesFrom($channels),
                ],
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load live channels right now.', $e, [
                'category' => $category,
            ]);
        }
    }

    /**
     * Featured + category-grouped payload for the Home screen "Live TV" row.
     */
    public function home(): JsonResponse
    {
        try {
            $payload = Cache::remember(
                CatalogCache::LIVE_HOME_KEY,
                CatalogCache::LIVE_TTL_SECONDS,
                function () {
                    $channels = $this->cachedListing();

                    $featured = array_values(array_filter(
                        $channels,
                        fn (array $channel) => (bool) ($channel['is_featured'] ?? false)
                    ));

                    // An empty featured list must not render an empty Home row.
                    if ($featured === []) {
                        $featured = $channels;
                    }

                    return [
                        'featured_channels' => array_slice($featured, 0, self::HOME_ROW_LIMIT),
                        'channels' => array_slice($channels, 0, self::HOME_ROW_LIMIT),
                        'categories' => $this->categoriesFrom($channels),
                    ];
                }
            );

            return response()->json([
                'success' => true,
                'data' => $payload,
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load live TV right now.', $e);
        }
    }

    /**
     * Channel detail plus the playback descriptor for the resolved source type.
     */
    public function show(Request $request, string $slug): JsonResponse
    {
        try {
            $channel = LiveChannel::query()
                ->active()
                ->where('slug', $slug)
                ->first();

            // Legacy / mistyped slugs: try URL-decoded + slugified forms so a
            // row like "AFROVIBES TV" remains reachable after clients encode it.
            if (!$channel) {
                $decoded = rawurldecode($slug);
                $candidates = array_values(array_unique(array_filter([
                    $decoded,
                    str_replace('+', ' ', $decoded),
                    \Illuminate\Support\Str::slug($decoded),
                ])));

                $channel = LiveChannel::query()
                    ->active()
                    ->whereIn('slug', $candidates)
                    ->first();
            }

            if (!$channel) {
                return response()->json([
                    'success' => false,
                    'message' => 'Live channel not found.',
                ], 404);
            }

            // Detail is not cached as an Eloquent blob — mirrors / resolved
            // YouTube ids must stay fresh for failover.
            $user = auth('sanctum')->user();

            return response()->json([
                'success' => true,
                'data' => [
                    'channel' => $channel->toPlaybackArray($user),
                    'playback' => $this->playbackDescriptor($channel, $user),
                ],
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load this live channel right now.', $e, [
                'slug' => $slug,
            ]);
        }
    }

    /**
     * The client selects its player from `type`; unentitled premium channels
     * resolve to a null descriptor so no URL leaves the server.
     *
     * @return array<string, mixed>|null
     */
    private function playbackDescriptor(LiveChannel $channel, ?object $user): ?array
    {
        $payload = $channel->toPlaybackArray($user);

        if ($payload['requires_subscription']) {
            return null;
        }

        if ($channel->isYoutube()) {
            // The official player needs a playable broadcast id. A channel id
            // is identity only — resolving it to the current live broadcast is
            // server-side work that does not exist yet, so a row without a
            // video id is not playable.
            if (blank($payload['youtube_video_id'])) {
                return null;
            }

            return [
                'type' => LiveChannel::SOURCE_YOUTUBE,
                'is_live' => true,
                'video_id' => $payload['youtube_video_id'],
                'channel_id' => $payload['youtube_channel_id'],
            ];
        }

        if (blank($payload['stream_url'])) {
            return null;
        }

        return [
            'type' => LiveChannel::SOURCE_HLS,
            'is_live' => true,
            'url' => $payload['stream_url'],
            'fallback_urls' => $payload['fallback_urls'] ?? [],
            'suggested_max_height' => 360,
        ];
    }

    /**
     * Active channels as listing rows. Shared across every live endpoint so a
     * burst of Home loads costs one query.
     *
     * @return array<int, array<string, mixed>>
     */
    private function cachedListing(): array
    {
        return Cache::remember(
            CatalogCache::LIVE_CHANNELS_KEY,
            CatalogCache::LIVE_TTL_SECONDS,
            fn () => $this->buildListingRows()
        );
    }

    /**
     * @return array<int, array<string, mixed>>
     */
    private function buildListingRows(): array
    {
        $channels = LiveChannel::query()
            ->active()
            ->orderByDesc('is_featured')
            ->orderBy('name')
            ->limit(self::MAX_CHANNELS)
            ->get();

        if ($channels->isEmpty()) {
            return [];
        }

        $now = now();
        $currentByChannel = EpgProgram::query()
            ->whereIn('live_channel_id', $channels->pluck('id'))
            ->current($now)
            ->orderByDesc('start_at')
            ->get()
            ->unique('live_channel_id')
            ->keyBy('live_channel_id');

        return $channels->map(function (LiveChannel $channel) use ($currentByChannel) {
            $program = $currentByChannel->get($channel->id);
            $channel->setRelation(
                'epgPrograms',
                $program ? collect([$program]) : collect()
            );

            return $channel->toListingArray();
        })->all();
    }

    /**
     * Day guide for a channel (manual EPG rows).
     */
    public function epg(Request $request, string $slug): JsonResponse
    {
        $validated = $request->validate([
            'date' => ['nullable', 'date'],
        ]);

        try {
            $channel = LiveChannel::query()
                ->active()
                ->where('slug', $slug)
                ->first();

            if (! $channel) {
                $decoded = rawurldecode($slug);
                $channel = LiveChannel::query()
                    ->active()
                    ->whereIn('slug', array_values(array_unique(array_filter([
                        $decoded,
                        str_replace('+', ' ', $decoded),
                        \Illuminate\Support\Str::slug($decoded),
                    ]))))
                    ->first();
            }

            if (! $channel) {
                return response()->json([
                    'success' => false,
                    'message' => 'Live channel not found.',
                ], 404);
            }

            $date = $validated['date'] ?? now()->toDateString();

            $programs = EpgProgram::query()
                ->forChannel($channel->id)
                ->onDate($date)
                ->orderBy('start_at')
                ->get()
                ->map(fn (EpgProgram $p) => $p->toApiArray())
                ->values()
                ->all();

            return response()->json([
                'success' => true,
                'data' => [
                    'channel' => $channel->toListingArray(),
                    'date' => $date,
                    'programs' => $programs,
                    'current_program' => $channel->currentProgram()?->toApiArray(),
                ],
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load EPG right now.', $e, [
                'slug' => $slug,
            ]);
        }
    }

    /**
     * @param  array<int, array<string, mixed>>  $channels
     * @return array<int, string>
     */
    private function categoriesFrom(array $channels): array
    {
        return collect($channels)
            ->pluck('category')
            ->filter(fn ($category) => filled($category))
            ->unique()
            ->values()
            ->all();
    }

    /**
     * @param  array<string, mixed>  $context
     */
    private function failure(string $message, \Throwable $e, array $context = []): JsonResponse
    {
        \Log::error('Live channel API failed', $context + [
            'error' => $e->getMessage(),
            'file' => $e->getFile(),
            'line' => $e->getLine(),
        ]);

        return response()->json([
            'success' => false,
            'message' => $message,
        ], 500);
    }
}
