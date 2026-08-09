<?php

namespace App\Services;

use App\Models\LiveChannel;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

/**
 * Server-side YouTube Data API resolution. Credentials never leave Laravel.
 * Flutter only receives the current playable youtube_video_id via the
 * playback descriptor — it must not scrape or discover broadcasts itself.
 */
class YouTubeLiveResolver
{
    /**
     * Resolve (and optionally persist) the current live broadcast for a channel.
     *
     * @return array{ok: bool, video_id: ?string, reason: string}
     */
    public function resolve(LiveChannel $channel, bool $persist = true): array
    {
        $apiKey = config('live_tv.youtube_data_api_key');
        if (blank($apiKey)) {
            // Without an API key we can only sanity-check that a video id exists.
            if (filled($channel->youtube_video_id)) {
                return [
                    'ok' => true,
                    'video_id' => $channel->youtube_video_id,
                    'reason' => 'no_api_key_using_stored_id',
                ];
            }

            return ['ok' => false, 'video_id' => null, 'reason' => 'no_api_key'];
        }

        $channelId = $channel->youtube_channel_id;
        $cacheKey = filled($channelId)
            ? 'palm:live:yt:channel:' . $channelId
            : null;

        if ($cacheKey !== null) {
            $cached = Cache::get($cacheKey);
            if (is_array($cached) && filled($cached['video_id'] ?? null)) {
                if ($persist && $channel->youtube_video_id !== $cached['video_id']) {
                    $channel->forceFill(['youtube_video_id' => $cached['video_id']])->saveQuietly();
                    CatalogCache::forgetLiveChannel($channel->slug);
                    CatalogCache::flushLive();
                }

                return [
                    'ok' => true,
                    'video_id' => $cached['video_id'],
                    'reason' => 'cache_hit',
                ];
            }
        }

        $videoId = null;
        $reason = 'unknown';

        if (filled($channelId)) {
            $search = $this->searchLiveBroadcast($channelId, $apiKey);
            if ($search['ok'] && filled($search['video_id'])) {
                $videoId = $search['video_id'];
                $reason = 'search_live';
            } else {
                $reason = $search['reason'];
            }
        }

        if ($videoId === null && filled($channel->youtube_video_id)) {
            $videoId = $channel->youtube_video_id;
            $reason = 'stored_id';
        }

        if ($videoId === null) {
            return ['ok' => false, 'video_id' => null, 'reason' => $reason];
        }

        $status = $this->verifyVideo($videoId, $apiKey);
        if (!$status['ok']) {
            return ['ok' => false, 'video_id' => $videoId, 'reason' => $status['reason']];
        }

        if ($cacheKey !== null) {
            Cache::put($cacheKey, ['video_id' => $videoId], CatalogCache::LIVE_TTL_SECONDS);
        }

        if ($persist && $channel->youtube_video_id !== $videoId) {
            $channel->forceFill(['youtube_video_id' => $videoId])->saveQuietly();
            CatalogCache::forgetLiveChannel($channel->slug);
            CatalogCache::flushLive();
        }

        return ['ok' => true, 'video_id' => $videoId, 'reason' => $reason];
    }

    /**
     * @return array{ok: bool, video_id: ?string, reason: string}
     */
    private function searchLiveBroadcast(string $channelId, string $apiKey): array
    {
        try {
            $response = Http::timeout((int) config('live_tv.probe_timeout_seconds', 8))
                ->get('https://www.googleapis.com/youtube/v3/search', [
                    'part' => 'snippet',
                    'channelId' => $channelId,
                    'eventType' => 'live',
                    'type' => 'video',
                    'maxResults' => 1,
                    'key' => $apiKey,
                ]);

            if (!$response->successful()) {
                return ['ok' => false, 'video_id' => null, 'reason' => 'search_http_' . $response->status()];
            }

            $items = $response->json('items') ?? [];
            $videoId = $items[0]['id']['videoId'] ?? null;
            if (blank($videoId)) {
                return ['ok' => false, 'video_id' => null, 'reason' => 'no_live_broadcast'];
            }

            return ['ok' => true, 'video_id' => $videoId, 'reason' => 'ok'];
        } catch (\Throwable $e) {
            Log::warning('YouTube live search failed', [
                'channel_id' => $channelId,
                'error' => $e->getMessage(),
            ]);

            return ['ok' => false, 'video_id' => null, 'reason' => 'search_exception'];
        }
    }

    /**
     * @return array{ok: bool, reason: string}
     */
    private function verifyVideo(string $videoId, string $apiKey): array
    {
        try {
            $response = Http::timeout((int) config('live_tv.probe_timeout_seconds', 8))
                ->get('https://www.googleapis.com/youtube/v3/videos', [
                    'part' => 'status,snippet,liveStreamingDetails',
                    'id' => $videoId,
                    'key' => $apiKey,
                ]);

            if (!$response->successful()) {
                return ['ok' => false, 'reason' => 'videos_http_' . $response->status()];
            }

            $item = ($response->json('items') ?? [])[0] ?? null;
            if ($item === null) {
                return ['ok' => false, 'reason' => 'video_not_found'];
            }

            $privacy = $item['status']['privacyStatus'] ?? '';
            $embeddable = (bool) ($item['status']['embeddable'] ?? false);
            $live = isset($item['liveStreamingDetails']['actualStartTime'])
                && !isset($item['liveStreamingDetails']['actualEndTime']);

            // Prefer currently live; allow recently stored ids that are still public+embeddable
            // when the search API has no live hit (brief gaps between broadcasts).
            if ($privacy !== 'public') {
                return ['ok' => false, 'reason' => 'not_public'];
            }
            if (!$embeddable) {
                return ['ok' => false, 'reason' => 'not_embeddable'];
            }
            if (!$live) {
                return ['ok' => false, 'reason' => 'not_live'];
            }

            return ['ok' => true, 'reason' => 'live_embeddable'];
        } catch (\Throwable $e) {
            return ['ok' => false, 'reason' => 'videos_exception'];
        }
    }
}
