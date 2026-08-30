<?php

namespace App\Console\Commands;

use App\Jobs\PrecomputeClipsFeedJob;
use App\Services\Gateway\ClipsFeedService;
use Illuminate\Console\Command;

/**
 * Pre-warm ranked clips feeds via database queue (cPanel cron + queue:work).
 *
 * Default (--dispatch): guest + one batch of active users per run.
 * Scheduler runs every 5 min alongside queue:work bursts.
 */
class PrecomputeClipsFeeds extends Command
{
    protected $signature = 'palm:precompute-clips-feeds
                            {--user= : Precompute a single user id (guest when 0)}
                            {--sync : Run inline instead of queueing}
                            {--all : Sync all active users (manual / debugging only)}';

    protected $description = 'Pre-compute ranked clips feed IDs into database cache';

    public function handle(ClipsFeedService $clipsFeed): int
    {
        $singleUser = $this->option('user');
        if ($singleUser !== null && $singleUser !== '') {
            $userId = (int) $singleUser;

            return $this->runOne($clipsFeed, $userId > 0 ? $userId : null) ? self::SUCCESS : self::FAILURE;
        }

        if ($this->option('all')) {
            $this->warn('Sync mode: processing all active users (not for production cron).');
            $this->runOne($clipsFeed, null);
            foreach ($clipsFeed->activeUserIds() as $userId) {
                $this->runOne($clipsFeed, $userId);
            }

            return self::SUCCESS;
        }

        if ($this->option('sync')) {
            $count = count($clipsFeed->precompute(null));
            $this->info("Guest feed: {$count} clip ids cached (sync).");

            return self::SUCCESS;
        }

        // Default: batched queue dispatch (scheduler path).
        $dispatched = $clipsFeed->dispatchBatchedPrecompute();
        $batch = $clipsFeed->schedulerBatchSize();
        $this->info("Queued {$dispatched} precompute job(s) (guest + up to {$batch} active users).");

        return self::SUCCESS;
    }

    private function runOne(ClipsFeedService $clipsFeed, ?int $userId): bool
    {
        if (! $this->option('sync')) {
            PrecomputeClipsFeedJob::dispatch($userId);
            $label = $userId ?? 'guest';
            $this->line("  Queued: {$label}");

            return true;
        }

        $count = count($clipsFeed->precompute($userId));
        $label = $userId ?? 'guest';
        $this->line("  {$label}: {$count} clip ids cached");

        return true;
    }
}
