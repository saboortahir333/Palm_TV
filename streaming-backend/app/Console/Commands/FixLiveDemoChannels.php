<?php

namespace App\Console\Commands;

use App\Models\LiveChannel;
use App\Services\CatalogCache;
use App\Services\HlsLiveHealthProbe;
use Illuminate\Console\Command;
use Illuminate\Support\Str;

/**
 * One-shot ops fix for demo Live TV rows that make the app look "broken":
 * - VOD Tears of Steel registered as a live channel
 * - Slugs with spaces that never match GET /live/channels/{slug}
 * - Non-m3u8 "stream" URLs that still show as featured
 */
class FixLiveDemoChannels extends Command
{
    protected $signature = 'live:fix-demo-channels
                            {--dry-run : Print changes without writing}';

    protected $description = 'Replace VOD/broken demo live URLs with a real public live HLS and normalize bad slugs';

    /**
     * Public multi-bitrate MPEG-TS live HLS. Unified Streaming LL demos use
     * CMAF/.m4s and black-screen on many Android media_kit builds — do not use
     * those as the replacement origin.
     */
    private const REAL_LIVE_HLS =
        'https://rbmn-live.akamaized.net/hls/live/590964/BoRB-AT/master.m3u8';

    private const VOD_DEMO_MARKERS = [
        'tears-of-steel',
        'bigbuckbunny',
        'big_buck_bunny',
        'mux.dev/x36xhzz',
        'unified-streaming.com',
    ];

    public function handle(HlsLiveHealthProbe $probe): int
    {
        $dry = (bool) $this->option('dry-run');
        $changed = 0;

        foreach (LiveChannel::query()->cursor() as $channel) {
            $updates = [];

            $slug = (string) $channel->slug;
            if ($slug !== '' && preg_match('/\s/', $slug)) {
                $safe = Str::slug($slug);
                if ($safe === '') {
                    $safe = 'channel-'.$channel->id;
                }
                $candidate = $safe;
                $i = 2;
                while (
                    LiveChannel::query()
                        ->where('slug', $candidate)
                        ->where('id', '!=', $channel->id)
                        ->exists()
                ) {
                    $candidate = $safe.'-'.$i;
                    $i++;
                }
                $updates['slug'] = $candidate;
            }

            if ($channel->source_type !== LiveChannel::SOURCE_YOUTUBE) {
                $url = (string) ($channel->stream_url ?? '');
                $needsLiveUrl = $url === '';

                foreach (self::VOD_DEMO_MARKERS as $marker) {
                    if ($url !== '' && str_contains(mb_strtolower($url), $marker)) {
                        $needsLiveUrl = true;
                        break;
                    }
                }

                if (! $needsLiveUrl && $url !== '') {
                    $health = $probe->probe($url);
                    if (! ($health['ok'] ?? false)) {
                        $needsLiveUrl = true;
                        $this->warn(sprintf(
                            '  #%d "%s" probe failed (%s) — will replace with live demo HLS',
                            $channel->id,
                            $channel->name,
                            $health['reason'] ?? 'unknown'
                        ));
                    }
                }

                if ($needsLiveUrl) {
                    $updates['stream_url'] = self::REAL_LIVE_HLS;
                    $updates['last_status'] = LiveChannel::HEALTH_HEALTHY;
                }
            }

            $logo = (string) ($channel->logo_path ?? '');
            if (str_contains($logo, 'mytv256.com')) {
                $updates['logo_path'] = null;
            }

            if ($updates === []) {
                continue;
            }

            $this->line(sprintf(
                '%s #%d "%s": %s',
                $dry ? '[dry-run]' : '[update]',
                $channel->id,
                $channel->name,
                json_encode($updates, JSON_UNESCAPED_SLASHES)
            ));

            if (! $dry) {
                $channel->fill($updates);
                $channel->save();
            }
            $changed++;
        }

        if (! $dry && $changed > 0) {
            CatalogCache::flushLive();
        }

        $this->info($dry
            ? "Dry-run complete ({$changed} channel(s) would change)."
            : "Updated {$changed} channel(s). Cache flushed.");

        return self::SUCCESS;
    }
}
