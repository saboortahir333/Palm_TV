<?php

namespace App\Console\Commands;

use App\Models\PlaybackEvent;
use App\Models\Video;
use App\Services\CatalogCache;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;

/**
 * Spark-style recommendation substitute: recompute trending_score from
 * recent playback_events + play_count. Run via scheduler (free on cPanel cron).
 */
class RecomputeTrending extends Command
{
    protected $signature = 'palm:recompute-trending {--days=7 : Lookback window in days}';

    protected $description = 'Recompute video trending_score from recent playback events';

    public function handle(): int
    {
        if (!\Illuminate\Support\Facades\Schema::hasColumn('videos', 'trending_score')) {
            $this->error('videos.trending_score missing — run migrations first.');

            return self::FAILURE;
        }

        $days = max(1, (int) $this->option('days'));
        $since = now()->subDays($days);

        $this->info("Recomputing trending scores (last {$days} days)...");

        // Reset scores
        Video::query()->update(['trending_score' => 0]);

        $weights = [
            'play_start' => 2,
            'play_progress' => 1,
            'play_complete' => 5,
        ];

        $rows = PlaybackEvent::query()
            ->select('video_id', 'event_type', DB::raw('COUNT(*) as cnt'))
            ->whereNotNull('video_id')
            ->where('created_at', '>=', $since)
            ->whereIn('event_type', array_keys($weights))
            ->groupBy('video_id', 'event_type')
            ->get();

        $scores = [];
        foreach ($rows as $row) {
            $vid = (int) $row->video_id;
            $w = $weights[$row->event_type] ?? 0;
            $scores[$vid] = ($scores[$vid] ?? 0) + ((int) $row->cnt * $w);
        }

        // Blend in lifetime play_count (light weight)
        Video::query()
            ->where('is_active', true)
            ->select('id', 'play_count')
            ->orderBy('id')
            ->chunkById(200, function ($videos) use (&$scores) {
                foreach ($videos as $video) {
                    $scores[$video->id] = ($scores[$video->id] ?? 0) + (int) floor($video->play_count / 10);
                }
            });

        arsort($scores);
        $updated = 0;
        foreach ($scores as $videoId => $score) {
            if ($score <= 0) {
                continue;
            }
            Video::where('id', $videoId)->update(['trending_score' => min(4294967295, (int) $score)]);
            $updated++;
        }

        Cache::forget(CatalogCache::TRENDING_KEY);
        Cache::forget(CatalogCache::HOME_GUEST_KEY);
        app(\App\Services\Gateway\ClipsFeedService::class)->forgetGuest();

        $this->info("Updated trending_score on {$updated} videos.");

        return self::SUCCESS;
    }
}
