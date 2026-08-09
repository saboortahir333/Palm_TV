<?php

namespace App\Console\Commands;

use App\Models\WatchHistory;
use Illuminate\Console\Command;

class PruneWatchHistory extends Command
{
    protected $signature = 'palm:prune-watch-history {--days=1 : Delete history older than this many days}';

    protected $description = 'Prune stale watch history rows (avoid DELETE on every API read/write)';

    public function handle(): int
    {
        $days = max(1, (int) $this->option('days'));
        $deleted = WatchHistory::where('updated_at', '<', now()->subDays($days))->delete();
        $this->info("Pruned {$deleted} watch history row(s) older than {$days} day(s).");

        return self::SUCCESS;
    }
}
