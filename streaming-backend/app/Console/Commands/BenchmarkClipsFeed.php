<?php

namespace App\Console\Commands;

use App\Services\Gateway\ClipsFeedService;
use App\Services\Gateway\MovieCatalogService;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Cache;

/**
 * Measure clips feed latency: live query vs precomputed cache hydration.
 */
class BenchmarkClipsFeed extends Command
{
    protected $signature = 'palm:benchmark-clips-feed {--iterations=5 : Number of timed runs per path}';

    protected $description = 'Benchmark GET /v1/media/clips live vs precomputed cache path';

    public function handle(ClipsFeedService $clipsFeed, MovieCatalogService $catalog): int
    {
        $iterations = max(1, (int) $this->option('iterations'));

        Cache::forget(ClipsFeedService::cacheKey(null));
        $liveMs = $this->timeMs($iterations, fn () => $catalog->clipsFeed(1, 20, null));

        $clipsFeed->precompute(null);
        $cachedMs = $this->timeMs($iterations, fn () => $catalog->clipsFeed(1, 20, null));

        $this->table(
            ['Path', 'Avg ms', 'Iterations'],
            [
                ['live (cache miss)', number_format($liveMs, 2), $iterations],
                ['precomputed (cache hit)', number_format($cachedMs, 2), $iterations],
            ]
        );

        if ($liveMs > 0) {
            $pct = round((1 - ($cachedMs / $liveMs)) * 100, 1);
            $this->info("Precomputed path is ~{$pct}% faster (in-process, excludes HTTP/network).");
        }

        return self::SUCCESS;
    }

    private function timeMs(int $iterations, callable $fn): float
    {
        $total = 0.0;
        for ($i = 0; $i < $iterations; $i++) {
            $start = hrtime(true);
            $fn();
            $total += (hrtime(true) - $start) / 1_000_000;
        }

        return $total / $iterations;
    }
}
