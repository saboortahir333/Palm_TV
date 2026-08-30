<?php

namespace App\Jobs;

use App\Jobs\PrecomputeClipsFeedJob;
use App\Models\PlaybackEvent;
use App\Models\Video;
use App\Models\WatchHistory;
use App\Services\CatalogCache;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\Schema;

/**
 * Playback event ingestion after the HTTP response (keeps /v1/events fast).
 * No queue worker required. When Redis queues are enabled later, add ShouldQueue.
 */
class ProcessPlaybackEventsJob
{
    use Dispatchable;
    use Queueable;

    /** @param  list<array<string, mixed>>  $events */
    public function __construct(
        public readonly ?int $userId,
        public readonly array $events,
    ) {}

    public function handle(): void
    {
        $allowed = ['play_start', 'play_progress', 'play_complete', 'play_error', 'download_complete'];
        $playStarts = [];

        foreach (array_slice($this->events, 0, 50) as $item) {
            if (!is_array($item)) {
                continue;
            }

            $type = (string) ($item['event_type'] ?? '');
            if (!in_array($type, $allowed, true)) {
                continue;
            }

            $videoId = isset($item['video_id']) ? (int) $item['video_id'] : null;
            if ($videoId !== null && $videoId <= 0) {
                $videoId = null;
            }

            PlaybackEvent::create([
                'user_id' => $this->userId,
                'video_id' => $videoId,
                'event_type' => $type,
                'position_seconds' => isset($item['position_seconds']) ? (int) $item['position_seconds'] : null,
                'error_code' => isset($item['error_code']) ? mb_substr((string) $item['error_code'], 0, 64) : null,
                'meta' => is_array($item['meta'] ?? null) ? $item['meta'] : null,
            ]);

            if ($type === 'play_start' && $videoId) {
                $playStarts[$videoId] = true;
            }

            if ($type === 'play_progress' && $this->userId && $videoId && isset($item['position_seconds'])) {
                WatchHistory::updateOrCreate(
                    ['user_id' => $this->userId, 'video_id' => $videoId],
                    [
                        'position_seconds' => max(0, (int) $item['position_seconds']),
                        'updated_at' => now(),
                    ]
                );
            }
        }

        if ($this->userId && $playStarts !== []) {
            $watchedClip = Video::query()
                ->whereIn('id', array_keys($playStarts))
                ->whereIn('video_type', ['clip', 'clips'])
                ->exists();

            if ($watchedClip) {
                try {
                    app(\App\Services\Gateway\ClipsFeedService::class)->forget($this->userId);
                    PrecomputeClipsFeedJob::dispatch($this->userId);
                } catch (\Throwable) {
                    // Non-fatal — feed falls back to live query until next cron warm.
                }
            }
        }

        if ($playStarts !== [] && Schema::hasColumn('videos', 'play_count')) {
            foreach (array_keys($playStarts) as $id) {
                Video::where('id', $id)->increment('play_count');
                // Detail cache only — do not flush home catalog.
                CatalogCache::forgetVideo($id);
            }
        }
    }
}
