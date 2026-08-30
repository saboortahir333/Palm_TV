<?php

namespace App\Services\Gateway;

use App\Models\EpgProgram;
use App\Models\LiveChannel;
use App\Services\CatalogCache;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\Str;

/**
 * Live TV line-ups and EPG — Redis cache-aside for shared listings.
 */
class LiveStreamingService
{
    private const MAX_CHANNELS = 200;
    private const HOME_ROW_LIMIT = 20;

    /**
     * @return array{channels: array<int, array<string, mixed>>, categories: array<int, string>}
     */
    public function listing(?string $category = null): array
    {
        $channels = $this->cachedListing();

        if ($category !== null) {
            $needle = mb_strtolower($category);
            $channels = array_values(array_filter(
                $channels,
                fn (array $channel) => mb_strtolower((string) ($channel['category'] ?? '')) === $needle
            ));
        }

        return [
            'channels' => $channels,
            'categories' => $this->categoriesFrom($channels),
        ];
    }

    /**
     * @return array{featured_channels: array, channels: array, categories: array}
     */
    public function home(): array
    {
        return CacheAside::remember(
            CatalogCache::LIVE_HOME_KEY,
            CatalogCache::LIVE_TTL_SECONDS,
            function () {
                $channels = $this->cachedListing();

                $featured = array_values(array_filter(
                    $channels,
                    fn (array $channel) => (bool) ($channel['is_featured'] ?? false)
                ));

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
    }

    /**
     * @return array{channel: array, playback: array|null}|null
     */
    public function show(string $slug, $user): ?array
    {
        $channel = $this->resolveChannel($slug);
        if (! $channel) {
            return null;
        }

        return [
            'channel' => $channel->toPlaybackArray($user),
            'playback' => $this->playbackDescriptor($channel, $user),
        ];
    }

    /**
     * @return array{channel: array, date: string, programs: array, current_program: array|null}|null
     */
    public function epg(string $slug, string $date): ?array
    {
        $channel = $this->resolveChannel($slug);
        if (! $channel) {
            return null;
        }

        $programs = CacheAside::remember(
            CatalogCache::epgKey($channel->slug, $date),
            CatalogCache::EPG_TTL_SECONDS,
            fn () => EpgProgram::query()
                ->forChannel($channel->id)
                ->onDate($date)
                ->orderBy('start_at')
                ->get()
                ->map(fn (EpgProgram $p) => $p->toApiArray())
                ->values()
                ->all()
        );

        return [
            'channel' => $channel->toListingArray(),
            'date' => $date,
            'programs' => $programs,
            'current_program' => $channel->currentProgram()?->toApiArray(),
        ];
    }

    public function resolveChannel(string $slug): ?LiveChannel
    {
        $channel = LiveChannel::query()
            ->active()
            ->hlsOnly()
            ->where('slug', $slug)
            ->first();

        if (! $channel) {
            $decoded = rawurldecode($slug);
            $candidates = array_values(array_unique(array_filter([
                $decoded,
                str_replace('+', ' ', $decoded),
                Str::slug($decoded),
            ])));

            $channel = LiveChannel::query()
                ->active()
                ->hlsOnly()
                ->whereIn('slug', $candidates)
                ->first();
        }

        return $channel;
    }

    /**
     * @return array<string, mixed>|null
     */
    public function playbackDescriptor(LiveChannel $channel, ?object $user): ?array
    {
        $payload = $channel->toPlaybackArray($user);

        if ($payload['requires_subscription']) {
            return null;
        }

        if (blank($payload['stream_url'])) {
            return null;
        }

        return [
            'type' => LiveChannel::SOURCE_HLS,
            'is_live' => true,
            'url' => $payload['stream_url'],
            'fallback_urls' => $payload['fallback_urls'] ?? [],
            'playback_hints' => config('live_tv.playback_hints', []),
            'abr_manifests' => $this->manifestUrls($channel, $user),
        ];
    }

    /**
     * Signed capped-ladder manifest URLs, keyed by quality cap.
     *
     * Only rungs at or below the viewer's plan cap are exposed so clients cannot
     * request a higher ladder via tampered keys.
     *
     * @return array<string, string>
     */
    private function manifestUrls(LiveChannel $channel, ?object $user = null): array
    {
        $userMax = $this->viewerMaxHeight($user);

        $ttl = (int) config('live_tv.manifest_link_ttl_minutes', 360);
        $expiry = now()->addMinutes($ttl);

        $urls = ['auto' => URL::temporarySignedRoute(
            'live.manifest',
            $expiry,
            ['slug' => $channel->slug, 'max_height' => $userMax]
        )];

        foreach ((array) config('live_tv.manifest_caps', [480, 720, 1080]) as $cap) {
            $cap = (int) $cap;
            if ($cap <= 0 || $cap > $userMax) {
                continue;
            }
            $urls[(string) $cap] = URL::temporarySignedRoute(
                'live.manifest',
                $expiry,
                ['slug' => $channel->slug, 'max_height' => $cap]
            );
        }

        return $urls;
    }

    private function viewerMaxHeight(?object $user): int
    {
        if ($user === null) {
            return 480;
        }

        if (method_exists($user, 'playbackMaxHeight')) {
            return max(480, (int) $user->playbackMaxHeight());
        }

        if (method_exists($user, 'entitlementPayload')) {
            $payload = $user->entitlementPayload();

            return max(
                480,
                \App\Models\User::qualityLabelToHeight(
                    (string) ($payload['max_quality'] ?? '480p')
                )
            );
        }

        return 480;
    }

    /**
     * @return array<int, array<string, mixed>>
     */
    public function cachedListing(): array
    {
        return CacheAside::remember(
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
            ->hlsOnly()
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
}
