<?php

namespace App\Console\Commands;

use App\Models\LiveChannel;
use App\Services\Gateway\HlsManifestProxy;
use Illuminate\Console\Command;

/**
 * Reports each channel's HLS variant ladder.
 *
 * A channel with only one rendition can never adapt to a weak connection no
 * matter what the player does — the fix for those is replacing the channel (or
 * transcoding it ourselves), not tuning playback.
 */
class ProbeLiveLadders extends Command
{
    protected $signature = 'live:probe-ladders {--slug= : Probe a single channel}';

    protected $description = 'Report the HLS variant ladder for each live channel';

    public function handle(HlsManifestProxy $proxy): int
    {
        $query = LiveChannel::query()->active()->hlsOnly()->orderBy('name');

        if ($slug = $this->option('slug')) {
            $query->where('slug', $slug);
        }

        $channels = $query->get();
        if ($channels->isEmpty()) {
            $this->warn('No active HLS channels found.');

            return self::SUCCESS;
        }

        $rows = [];
        $singleVariant = 0;
        $unreachable = 0;

        foreach ($channels as $channel) {
            $probe = $proxy->describe((string) $channel->stream_url);
            $ladder = $probe['variants'];

            if ($ladder === []) {
                $probe['reason'] === 'media playlist (single rendition)'
                    ? $singleVariant++
                    : $unreachable++;
                $rows[] = [$channel->slug, '—', $probe['reason'], 'NO'];

                continue;
            }

            if (count($ladder) < 2) {
                $singleVariant++;
            }

            $heights = implode(', ', array_map(
                fn (array $v) => $v['height'] > 0
                    ? $v['height'].'p'
                    : round($v['bandwidth'] / 1000).'kbps',
                $ladder
            ));

            $rows[] = [
                $channel->slug,
                (string) count($ladder),
                $heights,
                count($ladder) >= 2 ? 'YES' : 'NO',
            ];
        }

        $this->table(['Channel', 'Variants', 'Ladder', 'Adapts?'], $rows);

        $this->newLine();
        $this->line(sprintf('Probed %d channel(s).', $channels->count()));
        if ($singleVariant > 0 || $unreachable > 0) {
            $this->warn(sprintf(
                '%d cannot adapt on weak connections (single rendition or unreachable from this server).',
                $singleVariant + $unreachable
            ));
        }

        return self::SUCCESS;
    }
}
