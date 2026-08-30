<?php

namespace App\Jobs;

use App\Services\Gateway\ClipsFeedService;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;

/**
 * Pre-compute one user's (or guest) ranked clips feed into database cache.
 *
 * Processed by cPanel cron: queue:work --stop-when-empty --max-time=250
 */
class PrecomputeClipsFeedJob implements ShouldQueue
{
    use Dispatchable;
    use InteractsWithQueue;
    use Queueable;
    use SerializesModels;

    public int $tries = 1;

    public int $timeout = 120;

    public function __construct(
        public readonly ?int $userId,
    ) {
        $this->onConnection('database');
        $this->onQueue('default');
    }

    public function handle(ClipsFeedService $clipsFeed): void
    {
        $clipsFeed->precompute($this->userId);
    }
}
