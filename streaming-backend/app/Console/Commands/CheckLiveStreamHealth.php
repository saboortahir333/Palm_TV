<?php

namespace App\Console\Commands;

use App\Models\LiveChannel;
use App\Models\LiveChannelStream;
use App\Services\CatalogCache;
use App\Services\HlsLiveHealthProbe;
use App\Services\YouTubeLiveResolver;
use Illuminate\Console\Command;

/**
 * Phase 3 reliability cron: probe HLS freshness / resolve YouTube live IDs,
 * then apply tolerant healthy → degraded → offline transitions.
 *
 * cPanel: schedule `php artisan streams:check` every 15–60 minutes
 * (also registered in routes/console.php).
 */
class CheckLiveStreamHealth extends Command
{
    protected $signature = 'streams:check
                            {--channel= : Optional live_channels.id to check a single row}';

    protected $description = 'Verify live channel HLS freshness and YouTube broadcast status';

    public function handle(HlsLiveHealthProbe $hlsProbe, YouTubeLiveResolver $youtube): int
    {
        $query = LiveChannel::query()->orderBy('id');
        if ($this->option('channel')) {
            $query->where('id', (int) $this->option('channel'));
        }

        $channels = $query->get();
        $ok = 0;
        $fail = 0;

        foreach ($channels as $channel) {
            $result = $channel->isYoutube()
                ? $youtube->resolve($channel, persist: true)
                : $this->probeHlsChannel($channel, $hlsProbe);

            $healthy = (bool) ($result['ok'] ?? false);
            $reason = (string) ($result['reason'] ?? '');

            $this->applyHealthTransition($channel, $healthy, $reason);

            if ($healthy) {
                $ok++;
                $this->line("OK  #{$channel->id} {$channel->slug} ({$reason})");
            } else {
                $fail++;
                $this->warn("FAIL #{$channel->id} {$channel->slug} ({$reason}) status={$channel->last_status}");
            }
        }

        CatalogCache::flushLive();
        $this->info("Checked {$channels->count()} channels — ok={$ok} fail={$fail}");

        return self::SUCCESS;
    }

    /**
     * Primary URL first; if it fails, try active mirrors (does not flip primary).
     *
     * @return array{ok: bool, reason: string}
     */
    private function probeHlsChannel(LiveChannel $channel, HlsLiveHealthProbe $probe): array
    {
        $urls = [];
        if (filled($channel->stream_url)) {
            $urls[] = $channel->stream_url;
        }

        $mirrors = LiveChannelStream::query()
            ->where('live_channel_id', $channel->id)
            ->where('is_active', true)
            ->orderBy('priority')
            ->pluck('url')
            ->all();

        foreach ($mirrors as $mirror) {
            if ($mirror !== '' && !in_array($mirror, $urls, true)) {
                $urls[] = $mirror;
            }
        }

        if ($urls === []) {
            return ['ok' => false, 'reason' => 'no_url'];
        }

        $lastReason = 'unknown';
        foreach ($urls as $url) {
            $result = $probe->probe($url);
            $lastReason = $result['reason'];
            if ($result['ok']) {
                return ['ok' => true, 'reason' => $lastReason];
            }
        }

        return ['ok' => false, 'reason' => $lastReason];
    }

    private function applyHealthTransition(LiveChannel $channel, bool $healthy, string $reason): void
    {
        $degradedAt = (int) config('live_tv.fail_threshold_degraded', 2);
        $offlineAt = (int) config('live_tv.fail_threshold_offline', 5);

        if ($healthy) {
            $wasHealthOffline = $channel->deactivated_by_health;

            $channel->forceFill([
                'fail_count' => 0,
                'last_status' => LiveChannel::HEALTH_HEALTHY,
                'last_checked_at' => now(),
                'deactivated_by_health' => false,
                'is_active' => $wasHealthOffline ? true : $channel->is_active,
            ])->saveQuietly();

            return;
        }

        $fails = (int) $channel->fail_count + 1;
        $status = LiveChannel::HEALTH_HEALTHY;
        if ($fails >= $offlineAt) {
            $status = LiveChannel::HEALTH_OFFLINE;
        } elseif ($fails >= $degradedAt) {
            $status = LiveChannel::HEALTH_DEGRADED;
        }

        $updates = [
            'fail_count' => $fails,
            'last_status' => $status,
            'last_checked_at' => now(),
        ];

        if ($status === LiveChannel::HEALTH_OFFLINE) {
            $updates['is_active'] = false;
            $updates['deactivated_by_health'] = true;
        }

        $channel->forceFill($updates)->saveQuietly();
    }
}
