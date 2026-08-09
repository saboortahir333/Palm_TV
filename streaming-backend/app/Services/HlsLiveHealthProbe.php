<?php

namespace App\Services;

use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

/**
 * Proves an HLS live URL is actually playable — not merely HTTP 200.
 * HEAD is never used (many CDNs reject it; it proves nothing about freshness).
 */
class HlsLiveHealthProbe
{
    /**
     * @return array{ok: bool, reason: string}
     */
    public function probe(string $url): array
    {
        $timeout = (int) config('live_tv.probe_timeout_seconds', 8);
        $maxAge = (int) config('live_tv.hls_segment_max_age_seconds', 90);

        try {
            $response = Http::timeout($timeout)
                ->withHeaders(['Accept' => 'application/vnd.apple.mpegurl, application/x-mpegURL, */*'])
                ->get($url);

            if (!$response->successful()) {
                return ['ok' => false, 'reason' => 'http_' . $response->status()];
            }

            $body = trim((string) $response->body());
            if ($body === '' || !str_contains($body, '#EXTM3U')) {
                return ['ok' => false, 'reason' => 'not_m3u8'];
            }

            // Master playlist → resolve first media playlist and probe that.
            if (str_contains($body, '#EXT-X-STREAM-INF')) {
                $mediaUrl = $this->firstMediaPlaylistUrl($body, $url);
                if ($mediaUrl === null) {
                    return ['ok' => false, 'reason' => 'master_without_variants'];
                }

                return $this->probeMediaPlaylist($mediaUrl, $timeout, $maxAge);
            }

            return $this->evaluateMediaPlaylistBody($body, $maxAge, $url, $timeout);
        } catch (\Throwable $e) {
            Log::debug('HLS live probe failed', [
                'url' => $url,
                'error' => $e->getMessage(),
            ]);

            return ['ok' => false, 'reason' => 'exception'];
        }
    }

    /**
     * @return array{ok: bool, reason: string}
     */
    private function probeMediaPlaylist(string $url, int $timeout, int $maxAge): array
    {
        try {
            $response = Http::timeout($timeout)
                ->withHeaders(['Accept' => 'application/vnd.apple.mpegurl, application/x-mpegURL, */*'])
                ->get($url);

            if (!$response->successful()) {
                return ['ok' => false, 'reason' => 'media_http_' . $response->status()];
            }

            $body = trim((string) $response->body());
            if ($body === '' || !str_contains($body, '#EXTM3U')) {
                return ['ok' => false, 'reason' => 'media_not_m3u8'];
            }

            return $this->evaluateMediaPlaylistBody($body, $maxAge, $url, $timeout);
        } catch (\Throwable $e) {
            return ['ok' => false, 'reason' => 'media_exception'];
        }
    }

    /**
     * @return array{ok: bool, reason: string}
     */
    private function evaluateMediaPlaylistBody(
        string $body,
        int $maxAge,
        string $playlistUrl,
        int $timeout,
    ): array {
        if (!preg_match_all('/#EXTINF:([0-9.]+)/', $body, $matches) || empty($matches[1])) {
            return ['ok' => false, 'reason' => 'no_segments'];
        }

        // Complete VOD / ended-event playlists are NOT live. Treating them as
        // healthy caused Tears-of-Steel demos to pass streams:check and ship
        // as "Live TV" with laggy VOD-as-live playback.
        $isEnded = str_contains($body, '#EXT-X-ENDLIST');
        if ($isEnded) {
            return ['ok' => false, 'reason' => 'vod_or_event_complete'];
        }

        if (preg_match_all('/#EXT-X-PROGRAM-DATE-TIME:(.+)/', $body, $dates) && !empty($dates[1])) {
            $latest = end($dates[1]);
            try {
                $dt = new \DateTimeImmutable(trim($latest));
                $age = time() - $dt->getTimestamp();
                if ($age > $maxAge) {
                    return ['ok' => false, 'reason' => 'stale_program_date'];
                }
            } catch (\Throwable) {
                // Fall through to optional segment probe.
            }
        }

        // Optional cheap segment probe: GET first bytes of the last URI.
        $segmentUrl = $this->lastSegmentUrl($body, $playlistUrl);
        if ($segmentUrl !== null) {
            try {
                $seg = Http::timeout(min(5, $timeout))
                    ->withHeaders(['Range' => 'bytes=0-1023'])
                    ->get($segmentUrl);
                if (!$seg->successful() && $seg->status() !== 206) {
                    return ['ok' => false, 'reason' => 'segment_unreachable'];
                }
            } catch (\Throwable) {
                return ['ok' => false, 'reason' => 'segment_exception'];
            }
        }

        return ['ok' => true, 'reason' => 'ok'];
    }

    private function firstMediaPlaylistUrl(string $masterBody, string $masterUrl): ?string
    {
        $lines = preg_split('/\R/', $masterBody) ?: [];
        $sawStreamInf = false;

        foreach ($lines as $line) {
            $line = trim($line);
            if ($line === '' || str_starts_with($line, '#')) {
                if (str_starts_with($line, '#EXT-X-STREAM-INF')) {
                    $sawStreamInf = true;
                }
                continue;
            }
            if ($sawStreamInf) {
                return $this->absolutize($line, $masterUrl);
            }
        }

        return null;
    }

    private function lastSegmentUrl(string $mediaBody, string $playlistUrl): ?string
    {
        $lines = preg_split('/\R/', $mediaBody) ?: [];
        $last = null;

        foreach ($lines as $line) {
            $line = trim($line);
            if ($line === '' || str_starts_with($line, '#')) {
                continue;
            }
            $last = $line;
        }

        return $last !== null ? $this->absolutize($last, $playlistUrl) : null;
    }

    private function absolutize(string $ref, string $base): string
    {
        if (str_starts_with($ref, 'http://') || str_starts_with($ref, 'https://')) {
            return $ref;
        }

        $parts = parse_url($base);
        if ($parts === false || empty($parts['scheme']) || empty($parts['host'])) {
            return $ref;
        }

        $origin = $parts['scheme'] . '://' . $parts['host']
            . (isset($parts['port']) ? ':' . $parts['port'] : '');

        if (str_starts_with($ref, '/')) {
            return $origin . $ref;
        }

        $dir = isset($parts['path']) ? preg_replace('#/[^/]*$#', '/', $parts['path']) : '/';

        return $origin . $dir . $ref;
    }
}
