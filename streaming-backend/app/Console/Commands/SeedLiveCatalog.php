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
 * Only official, publicly distributed HLS linear feeds — no YouTube Live
 * embeds and no scraped IPTV dumps (Play Store / rights risk).
 */
class SeedLiveCatalog extends Command
{
    protected $signature = 'live:seed-live-catalog
                            {--dry-run : Show planned upserts without writing}
                            {--add=* : Extra HLS channels as Name|slug|category|https://...m3u8}
                            {--skip-probe : Do not HLS-probe URLs before insert}';

    protected $description = 'Seed official HLS live channels (Play Store–safe catalog)';

    /**
     * Public MPEG-TS live HLS from official broadcasters / rights holders.
     *
     * @var array<int, array<string, mixed>>
     */
    private const HLS_CATALOG = [
        [
            'name' => 'AFROVIBES TV',
            'slug' => 'afrovibes-tv',
            'category' => 'Music',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://stream.ecable.tv/afrobeats/index.m3u8',
            'logo_path' => 'https://www.afrovibes.com/favicon.ico',
            'featured' => true,
            'description' => 'Afrobeats live linear channel (official HLS / MPEG-TS).',
        ],
        [
            'name' => 'Red Bull TV',
            'slug' => 'red-bull-tv',
            'category' => 'Sports & Entertainment',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://rbmn-live.akamaized.net/hls/live/590964/BoRB-AT/master.m3u8',
            'logo_path' => 'https://static.wikia.nocookie.net/logopedia/images/3/3c/Red_Bull_TV.svg/revision/latest/scale-to-width-down/500?cb=20180423100712',
            'featured' => true,
            'description' => 'Red Bull TV public live linear (official HLS / MPEG-TS).',
        ],
        [
            'name' => 'Bloomberg Live',
            'slug' => 'bloomberg-live',
            'category' => 'News',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://bloomberg.com/media-manifest/streams/us.m3u8',
            'logo_path' => 'https://www.bloomberg.com/bbicons/apple-touch-icon.png',
            'featured' => true,
            'description' => 'Bloomberg US live linear feed (official HLS / MPEG-TS).',
        ],
        [
            'name' => 'CNA Live',
            'slug' => 'cna-live',
            'category' => 'News',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://d2e1asnsl7br7b.cloudfront.net/7782e205e72f43aeb4a48ec97f66ebbe/index.m3u8',
            'logo_path' => 'https://upload.wikimedia.org/wikipedia/commons/thumb/8/83/CNA_new_logo.svg/500px-CNA_new_logo.svg.png',
            'featured' => true,
            'description' => 'Channel NewsAsia public live linear (official HLS / MPEG-TS).',
        ],
        [
            'name' => 'DW English',
            'slug' => 'dw-english',
            'category' => 'News',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://dwamdstream102.akamaized.net/hls/live/2015530/dwstream102/index.m3u8',
            'logo_path' => 'https://upload.wikimedia.org/wikipedia/commons/thumb/7/77/Deutsche_Welle_symbol_2012.svg/500px-Deutsche_Welle_symbol_2012.svg.png',
            'featured' => true,
            'description' => 'Deutsche Welle English live news (official public HLS).',
        ],
        [
            'name' => 'France 24 English',
            'slug' => 'france24-english',
            'category' => 'News',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://static.france24.com/live/F24_EN_LO_HLS/live_web.m3u8',
            'logo_path' => 'https://upload.wikimedia.org/wikipedia/commons/thumb/8/8a/France24.svg/500px-France24.svg.png',
            'featured' => true,
            'description' => 'France 24 English live news (official public HLS).',
        ],
        [
            'name' => 'Al Jazeera English',
            'slug' => 'al-jazeera-english',
            'category' => 'News',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://live-hls-web-aje.getaj.net/AJE/index.m3u8',
            'logo_path' => 'https://upload.wikimedia.org/wikipedia/en/thumb/f/f2/Aljazeera_eng.svg/500px-Aljazeera_eng.svg.png',
            'featured' => true,
            'description' => 'Al Jazeera English live news (official public HLS).',
        ],
        [
            'name' => 'NASA TV',
            'slug' => 'nasa-tv',
            'category' => 'Science',
            'source_type' => LiveChannel::SOURCE_HLS,
            'stream_url' => 'https://nasa-i.akamaihd.net/hls/live/253565/NASA-NTV1-Public/master.m3u8',
            'logo_path' => 'https://www.nasa.gov/wp-content/themes/nasa/assets/images/nasa-logo.svg',
            'featured' => false,
            'description' => 'NASA Television public education channel (official HLS).',
        ],
    ];

    /** Old Unified Streaming CMAF demos that black-screen on Android media_kit. */
    private const LEGACY_CMAF_DEMO_SLUGS = [
        'palm-live-demo',
        'live-reference-stream',
        'test-live-stream',
    ];

    /** Retired YouTube Live cartoon rows — hidden from catalog permanently. */
    private const RETIRED_YOUTUBE_SLUGS = [
        'moomin-cartoons-live',
        'peewees-playhouse-live',
        'sofia-the-first-live',
    ];

    public function handle(HlsLiveHealthProbe $probe): int
    {
        $dry = (bool) $this->option('dry-run');
        $skipProbe = (bool) $this->option('skip-probe');

        $rows = self::HLS_CATALOG;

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

            $this->line(($dry ? '[dry-run] ' : '[upsert] ').$row['slug'].' → '.$url);

            if (! $dry) {
                LiveChannel::query()->updateOrCreate(
                    ['slug' => $row['slug']],
                    $payload
                );
            }
            $ok++;
        }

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

            $retiredYoutube = LiveChannel::query()
                ->where(function ($q) {
                    $q->where('source_type', LiveChannel::SOURCE_YOUTUBE)
                        ->orWhereIn('slug', self::RETIRED_YOUTUBE_SLUGS);
                })
                ->update([
                    'is_active' => false,
                    'is_featured' => false,
                    'last_status' => LiveChannel::HEALTH_OFFLINE,
                ]);
            if ($retiredYoutube > 0) {
                $this->warn("Retired {$retiredYoutube} YouTube Live channel(s).");
            }

            if ($ok > 0 || $deactivated > 0 || $retiredYoutube > 0) {
                CatalogCache::flushLive();
            }
        }

        $this->info($dry
            ? "Dry-run complete — would upsert {$ok} channel(s), skipped {$fail}."
            : "Upserted {$ok} HLS channel(s), skipped {$fail}. YouTube Live rows retired. Cache flushed.");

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
