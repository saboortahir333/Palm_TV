<?php

namespace App\Services\Gateway;

use App\Models\LiveChannel;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

/**
 * Rewrites an upstream HLS master playlist into a capped variant ladder.
 *
 * Only the master playlist passes through this server. Variant URIs are
 * rewritten to absolute upstream URLs, so media playlists and segments still
 * stream device → origin CDN and cost us no bandwidth.
 *
 * Handing the player a full ladder (instead of one pinned variant) is what
 * lets ExoPlayer/AVPlayer adapt mid-stream on weak connections.
 */
class HlsManifestProxy
{
    public const KIND_MANIFEST = 'manifest';
    public const KIND_REDIRECT = 'redirect';

    /**
     * Rewritten master for [$channel], capped at [$maxHeight] (null = no cap).
     *
     * Returns a redirect when the upstream URL is already a media playlist —
     * there is no ladder to rewrite, so proxying it would only add latency.
     *
     * @return array{kind: string, body?: string, url?: string, variants?: array<int, array<string, mixed>>}
     */
    public function master(LiveChannel $channel, ?int $maxHeight = null): array
    {
        $upstream = (string) $channel->stream_url;
        if ($upstream === '') {
            return ['kind' => self::KIND_REDIRECT, 'url' => ''];
        }

        $cacheKey = sprintf(
            'live:master:%s:%s',
            $channel->slug,
            $maxHeight === null ? 'full' : (string) $maxHeight
        );

        $cached = Cache::get($cacheKey);
        if (is_array($cached)) {
            return $cached;
        }

        $body = $this->fetch($upstream);
        if ($body === null) {
            return ['kind' => self::KIND_REDIRECT, 'url' => $upstream];
        }

        if (! str_contains($body, '#EXT-X-STREAM-INF')) {
            $result = ['kind' => self::KIND_REDIRECT, 'url' => $upstream];
            Cache::put($cacheKey, $result, $this->ttl());

            return $result;
        }

        $parsed = $this->parse($body, $upstream);
        $variants = $this->applyCap($parsed['variants'], $maxHeight);

        if ($variants === []) {
            return ['kind' => self::KIND_REDIRECT, 'url' => $upstream];
        }

        $result = [
            'kind' => self::KIND_MANIFEST,
            'body' => $this->render($parsed['header'], $variants),
            'variants' => array_map(
                fn (array $v) => ['height' => $v['height'], 'bandwidth' => $v['bandwidth']],
                $variants
            ),
        ];

        Cache::put($cacheKey, $result, $this->ttl());

        return $result;
    }

    /**
     * Variant ladder for [$url], for health probes and admin reporting.
     *
     * @return array<int, array{height: int, bandwidth: int}>
     */
    public function ladder(string $url): array
    {
        return $this->describe($url)['variants'];
    }

    /**
     * Ladder plus the reason it is empty, so "we cannot reach this stream" is
     * never confused with "this stream has only one rendition".
     *
     * @return array{variants: array<int, array{height: int, bandwidth: int}>, reason: string}
     */
    public function describe(string $url): array
    {
        $probe = $this->fetchWithReason($url);
        $body = $probe['body'];

        if ($body === null) {
            return ['variants' => [], 'reason' => $probe['reason']];
        }

        if (! str_contains($body, '#EXT-X-STREAM-INF')) {
            return ['variants' => [], 'reason' => 'media playlist (single rendition)'];
        }

        $variants = array_map(
            fn (array $v) => ['height' => $v['height'], 'bandwidth' => $v['bandwidth']],
            $this->parse($body, $url)['variants']
        );

        return ['variants' => $variants, 'reason' => 'ok'];
    }

    private function fetch(string $url): ?string
    {
        return $this->fetchWithReason($url)['body'];
    }

    /**
     * @return array{body: string|null, reason: string}
     */
    private function fetchWithReason(string $url): array
    {
        try {
            $response = Http::withHeaders([
                'User-Agent' => (string) config('live_tv.probe_user_agent', 'PalmTV/1.0'),
                'Accept' => '*/*',
            ])
                ->timeout((int) config('live_tv.manifest_timeout', 8))
                ->get($url);

            if (! $response->successful()) {
                return ['body' => null, 'reason' => 'HTTP '.$response->status()];
            }

            $body = (string) $response->body();
            if ($body === '') {
                return ['body' => null, 'reason' => 'empty response'];
            }

            return ['body' => $body, 'reason' => 'ok'];
        } catch (\Throwable $e) {
            return ['body' => null, 'reason' => 'unreachable: '.class_basename($e)];
        }
    }

    /**
     * Splits a master into passthrough header lines and variant entries.
     *
     * @return array{header: array<int, string>, variants: array<int, array<string, mixed>>}
     */
    private function parse(string $body, string $baseUrl): array
    {
        $lines = preg_split('/\r\n|\r|\n/', $body) ?: [];
        $header = [];
        $variants = [];

        for ($i = 0; $i < count($lines); $i++) {
            $line = trim($lines[$i]);
            if ($line === '') {
                continue;
            }

            if (str_starts_with($line, '#EXT-X-STREAM-INF')) {
                $uri = null;
                for ($j = $i + 1; $j < count($lines); $j++) {
                    $candidate = trim($lines[$j]);
                    if ($candidate === '' || str_starts_with($candidate, '#')) {
                        continue;
                    }
                    $uri = $candidate;
                    $i = $j;
                    break;
                }

                if ($uri === null) {
                    continue;
                }

                $variants[] = [
                    'attrs' => $line,
                    'url' => $this->absolutize($baseUrl, $uri),
                    'height' => $this->heightOf($line),
                    'bandwidth' => (int) ($this->attr($line, 'BANDWIDTH') ?? 0),
                ];

                continue;
            }

            // Trick-play renditions are useless for live and only bloat the ladder.
            if (str_starts_with($line, '#EXT-X-I-FRAME-STREAM-INF')) {
                continue;
            }

            // Audio/subtitle groups must keep working, so absolutize their URIs.
            if (str_starts_with($line, '#EXT-X-MEDIA')) {
                $header[] = $this->absolutizeUriAttr($line, $baseUrl);

                continue;
            }

            if (str_starts_with($line, '#')) {
                $header[] = $line;
            }
        }

        if ($header === [] || $header[0] !== '#EXTM3U') {
            array_unshift($header, '#EXTM3U');
            $header = array_values(array_unique($header));
        }

        return ['header' => $header, 'variants' => $variants];
    }

    /**
     * Drops variants above [$maxHeight], keeping the lowest one as a floor so a
     * capped ladder is never empty. Sorted ascending so players that ignore
     * their bandwidth estimate still start on the safest rendition.
     *
     * @param  array<int, array<string, mixed>>  $variants
     * @return array<int, array<string, mixed>>
     */
    private function applyCap(array $variants, ?int $maxHeight): array
    {
        usort($variants, function (array $a, array $b) {
            $byBandwidth = $a['bandwidth'] <=> $b['bandwidth'];

            return $byBandwidth !== 0 ? $byBandwidth : $a['height'] <=> $b['height'];
        });

        if ($maxHeight === null || $maxHeight <= 0) {
            return $variants;
        }

        $capped = array_values(array_filter(
            $variants,
            fn (array $v) => $v['height'] === 0 || $v['height'] <= $maxHeight
        ));

        return $capped === [] ? [$variants[0]] : $capped;
    }

    /**
     * @param  array<int, string>  $header
     * @param  array<int, array<string, mixed>>  $variants
     */
    private function render(array $header, array $variants): string
    {
        $out = $header;
        foreach ($variants as $variant) {
            $out[] = $variant['attrs'];
            $out[] = $variant['url'];
        }

        return implode("\n", $out)."\n";
    }

    private function heightOf(string $attrLine): int
    {
        $resolution = $this->attr($attrLine, 'RESOLUTION');
        if ($resolution !== null && str_contains(mb_strtolower($resolution), 'x')) {
            $height = (int) preg_replace('/\D/', '', explode('x', mb_strtolower($resolution))[1] ?? '');
            if ($height > 0) {
                return $height;
            }
        }

        $name = $this->attr($attrLine, 'NAME');
        if ($name !== null) {
            $digits = (int) preg_replace('/\D/', '', $name);
            if ($digits > 0 && $digits <= 4320) {
                return $digits;
            }
        }

        return 0;
    }

    private function absolutizeUriAttr(string $line, string $baseUrl): string
    {
        return preg_replace_callback(
            '/URI="([^"]+)"/i',
            fn (array $m) => 'URI="'.$this->absolutize($baseUrl, $m[1]).'"',
            $line
        ) ?? $line;
    }

    private function absolutize(string $baseUrl, string $ref): string
    {
        if (str_starts_with($ref, 'http://') || str_starts_with($ref, 'https://')) {
            return $ref;
        }

        $base = parse_url($baseUrl);
        if (! isset($base['scheme'], $base['host'])) {
            return $ref;
        }

        $origin = $base['scheme'].'://'.$base['host'].(isset($base['port']) ? ':'.$base['port'] : '');

        if (str_starts_with($ref, '/')) {
            return $origin.$ref;
        }

        $path = $base['path'] ?? '/';
        $dir = substr($path, 0, (int) strrpos($path, '/') + 1);
        $query = isset($base['query']) ? '?'.$base['query'] : '';

        return $origin.$dir.$ref.(str_contains($ref, '?') ? '' : $query);
    }

    private function attr(string $line, string $name): ?string
    {
        if (preg_match('/'.preg_quote($name, '/').'=("[^"]*"|[^,]*)/i', $line, $m) !== 1) {
            return null;
        }

        return trim($m[1], '"');
    }

    private function ttl(): int
    {
        return (int) config('live_tv.manifest_cache_seconds', 300);
    }
}
