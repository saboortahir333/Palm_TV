<?php

namespace App\Console\Commands;

use App\Models\LiveChannel;
use App\Services\CatalogCache;
use App\Services\HlsLiveHealthProbe;
use Illuminate\Console\Command;

/**
 * Upsert real live channels for the Home Live row.
 *
 * HLS rows must be sliding-window live (probe rejects VOD ENDLIST) and should
 * use classic MPEG-TS (.ts) ABR — CMAF/fMP4 (.m4s) demos black-screen on many
 * Android media_kit builds (Unified Streaming LL was the failure mode).
 *
 * Cartoon / kids rows use official YouTube Live embeds only — never scraped
 * Cartoon Network / Disney IPTV .m3u8 dumps (Play Store / rights risk).
 */
class SeedLiveCatalog extends Command
{
    protected $signature = 'live:seed-live-catalog
                            {--dry-run : Show planned upserts without writing}
                            {--add=* : Extra HLS channels as Name|slug|category|https://...m3u8}
                            {--cartoons : Also seed official YouTube Live cartoon channels}
                            {--skip-probe : Do not HLS-probe URLs before insert}';

    protected $description = 'Seed real LIVE channels (TS HLS + optional official YouTube cartoons)';

    /**
     * Public MPEG-TS live HLS only (verified playable with media_kit on Android).
     *
     * @var array<int, array<string, mixed>>
     */
    private const HLS_CATALOG = [
        [
            'name' => 'AFROVIBES TV',
            'slug' => 'afrovibes-tv',
            'category' => 'Live TV',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://stream.ecable.tv/afrobeats/index.m3u8',
            'logo_path' => 'https://www.afrovibes.com/favicon.ico',
            'featured' => true,
            'description' => 'Afrobeats live linear channel (HLS / MPEG-TS).',
        ],
        [
            'name' => 'Red Bull TV',
            'slug' => 'red-bull-tv',
            'category' => 'Live TV',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://rbmn-live.akamaized.net/hls/live/590964/BoRB-AT/master.m3u8',
            'logo_path' => 'https://static.wikia.nocookie.net/logopedia/images/3/3c/Red_Bull_TV.svg/revision/latest/scale-to-width-down/500?cb=20180423100712',
            'featured' => true,
            'description' => 'Red Bull TV public live linear (HLS / MPEG-TS).',
        ],
        [
            'name' => 'Bloomberg Live',
            'slug' => 'bloomberg-live',
            'category' => 'News',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://bloomberg.com/media-manifest/streams/us.m3u8',
            'logo_path' => 'https://www.bloomberg.com/bbicons/apple-touch-icon.png',
            'featured' => true,
            'description' => 'Bloomberg US live linear feed (HLS / MPEG-TS).',
        ],
        [
            'name' => 'CNA Live',
            'slug' => 'cna-live',
            'category' => 'News',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://d2e1asnsl7br7b.cloudfront.net/7782e205e72f43aeb4a48ec97f66ebbe/index.m3u8',
            'logo_path' => 'https://upload.wikimedia.org/wikipedia/commons/thumb/8/83/CNA_new_logo.svg/500px-CNA_new_logo.svg.png',
            'featured' => true,
            'description' => 'Channel NewsAsia public live linear (HLS / MPEG-TS).',
        ],
    ];

    /** Old Unified Streaming CMAF demos that black-screen on Android media_kit. */
    private const LEGACY_CMAF_DEMO_SLUGS = [
        'palm-live-demo',
        'live-reference-stream',
        'test-live-stream',
    ];

    /**
     * Official YouTube 24/7 cartoon / kids live broadcasts.
     * Played only via youtube.com/embed WebView (Amendment A4).
     * Video ids can rotate — re-check in Filament if a stream ends.
     *
     * @var array<int, array<string, mixed>>
     */
    private const CARTOON_YOUTUBE_CATALOG = [
        [
            'name' => 'Moomin Cartoons Live',
            'slug' => 'moomin-cartoons-live',
            'category' => 'Cartoons',
            'source_type' => LiveChannel::SOURCE_YOUTUBE,
            'youtube_video_id' => 'lakxubncl_w',
            'youtube_channel_id' => null,
            'logo_path' => 'https://i.ytimg.com/vi/lakxubncl_w/hqdefault.jpg',
            'featured' => true,
            'description' => 'Official Moomin 24/7 YouTube Live (full episodes).',
        ],
        [
            'name' => "Pee-wee's Playhouse Live",
            'slug' => 'peewees-playhouse-live',
            'category' => 'Cartoons',
            'source_type' => LiveChannel::SOURCE_YOUTUBE,
            'youtube_video_id' => 'qeuk0KOF9MU',
            'youtube_channel_id' => null,
            'logo_path' => 'https://i.ytimg.com/vi/qeuk0KOF9MU/hqdefault.jpg',
            'featured' => true,
            'description' => "Official Shout! Studios Pee-wee's Playhouse 24/7 YouTube Live.",
        ],
        [
            'name' => 'Sofia the First Live',
            'slug' => 'sofia-the-first-live',
            'category' => 'Cartoons',
            'source_type' => LiveChannel::SOURCE_YOUTUBE,
            'youtube_video_id' => 'GpGd8QP3UFQ',
            'youtube_channel_id' => null,
            'logo_path' => 'https://i.ytimg.com/vi/GpGd8QP3UFQ/hqdefault.jpg',
            'featured' => true,
            'description' => 'Disney Jr. Sofia the First 24/7 YouTube Live (official embed). If playback is blocked by YouTube embed policy, deactivate in Filament.',
        ],
    ];

    public function handle(HlsLiveHealthProbe $probe): int
    {
        $dry = (bool) $this->option('dry-run');
        $skipProbe = (bool) $this->option('skip-probe');

        $rows = self::HLS_CATALOG;
        if ($this->option('cartoons')) {
            $rows = array_merge($rows, self::CARTOON_YOUTUBE_CATALOG);
        }

        foreach ($this->option('add') as $raw) {
            $parsed = $this->parseAdd((string) $raw);
            if ($parsed === null) {
                $this->error("Invalid --add format (use Name|slug|category|https://...m3u8): {$raw}");

                return self::FAILURE;
            }
            $rows[] = $parsed;
        }

        $ok = 0;
        $fail = 0;

        foreach ($rows as $row) {
            $source = $row['source_type'] ?? LiveChannel::SOURCE_HLS;

            if ($source === LiveChannel::SOURCE_HLS) {
                $url = (string) ($row['stream_url'] ?? '');
                if (! $skipProbe) {
                    $health = $probe->probe($url);
                    if (! ($health['ok'] ?? false)) {
                        $this->warn(sprintf(
                            'SKIP %s — HLS probe failed (%s)',
                            $row['slug'],
                            $health['reason'] ?? 'unknown'
                        ));
                        $fail++;
                        continue;
                    }
                    $this->line(sprintf('PROBE OK  %s (%s)', $row['slug'], $health['reason'] ?? 'ok'));
                }

                $payload = [
                    'name' => $row['name'],
                    'category' => $row['category'],
                    'source_type' => LiveChannel::SOURCE_HLS,
                    'stream_url' => $url,
                    'youtube_video_id' => null,
                    'youtube_channel_id' => null,
                    'logo_path' => $row['logo_path'] ?? null,
                    'description' => $row['description'] ?? null,
                    'is_active' => true,
                    'is_featured' => (bool) ($row['featured'] ?? true),
                    'is_premium' => false,
                    'last_status' => LiveChannel::HEALTH_HEALTHY,
                ];
                $label = $url;
            } else {
                $videoId = (string) ($row['youtube_video_id'] ?? '');
                if ($videoId === '') {
                    $this->warn('SKIP '.$row['slug'].' — missing youtube_video_id');
                    $fail++;
                    continue;
                }

                $payload = [
                    'name' => $row['name'],
                    'category' => $row['category'],
                    'source_type' => LiveChannel::SOURCE_YOUTUBE,
                    'stream_url' => null,
                    'youtube_video_id' => $videoId,
                    'youtube_channel_id' => $row['youtube_channel_id'] ?? null,
                    'logo_path' => $row['logo_path'] ?? null,
                    'description' => $row['description'] ?? null,
                    'is_active' => true,
                    'is_featured' => (bool) ($row['featured'] ?? true),
                    'is_premium' => false,
                    'last_status' => LiveChannel::HEALTH_HEALTHY,
                ];
                $label = 'youtube:'.$videoId;
            }

            $this->line(($dry ? '[dry-run] ' : '[upsert] ').$row['slug'].' → '.$label);

            if (! $dry) {
                LiveChannel::query()->updateOrCreate(
                    ['slug' => $row['slug']],
                    $payload
                );
            }
            $ok++;
        }

        // Old Unified / CMAF demos black-screen on Android media_kit — hide them.
        if (! $dry) {
            $deactivated = LiveChannel::query()
                ->where(function ($q) {
                    $q->whereIn('slug', self::LEGACY_CMAF_DEMO_SLUGS)
                        ->orWhere('stream_url', 'like', '%unified-streaming.com%');
                })
                ->update([
                    'is_active' => false,
                    'last_status' => LiveChannel::HEALTH_OFFLINE,
                ]);
            if ($deactivated > 0) {
                $this->warn("Deactivated {$deactivated} CMAF/Unified demo channel(s).");
            }
            if ($ok > 0 || $deactivated > 0) {
                CatalogCache::flushLive();
            }
        }

        $this->info($dry
            ? "Dry-run complete — would upsert {$ok} channel(s), skipped {$fail}."
            : "Upserted {$ok} channel(s), skipped {$fail}. Cache flushed.");

        if (! $this->option('cartoons')) {
            $this->comment('Tip: add official cartoon YouTube Live channels with:');
            $this->comment('  php artisan live:seed-live-catalog --cartoons');
        }

        return $fail > 0 && $ok === 0 ? self::FAILURE : self::SUCCESS;
    }

    /**
     * @return array<string, mixed>|null
     */
    private function parseAdd(string $raw): ?array
    {
        $parts = array_map('trim', explode('|', $raw));
        if (count($parts) < 4) {
            return null;
        }

        [$name, $slug, $category, $url] = $parts;
        if ($name === '' || $slug === '' || $url === '') {
            return null;
        }
        if (! str_starts_with($url, 'https://') || ! str_contains($url, '.m3u8')) {
            return null;
        }

        return [
            'name' => $name,
            'slug' => $slug,
            'category' => $category !== '' ? $category : 'Live TV',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => $url,
            'featured' => true,
            'description' => 'Added via live:seed-live-catalog --add',
        ];
    }
}
