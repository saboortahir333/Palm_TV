<?php

namespace App\Services\Gateway;

use App\Jobs\PrecomputeClipsFeedJob;
use App\Models\User;
use App\Models\Video;
use App\Models\WatchHistory;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Schema;

/**
 * Pre-computed per-user clips feed (ordered video IDs only).
 *
 * Production (cPanel): database cache + database queue. Ranking runs in
 * PrecomputeClipsFeedJob; API hydrates metadata on read.
 */
class ClipsFeedService
{
    private const BATCH_CURSOR_KEY = 'palm:clips:feed:batch-cursor';

    public static function cacheKey(?int $userId): string
    {
        return 'palm:clips:feed:'.($userId ?? 'guest');
    }

    public function ttlSeconds(): int
    {
        return max(300, (int) config('clips.feed.ttl_seconds', 10_800));
    }

    public function maxIds(): int
    {
        return max(50, (int) config('clips.feed.max_ids', 500));
    }

    public function activeUserDays(): int
    {
        return max(1, (int) config('clips.feed.active_user_days', 7));
    }

    public function schedulerBatchSize(): int
    {
        return max(1, (int) config('clips.feed.scheduler_batch_size', 20));
    }

    /**
     * @return list<int>
     */
    public function rankClipIds(?User $user): array
    {
        $query = Video::query()
            ->where('is_active', true)
            ->whereIn('video_type', ['clip', 'clips']);

        $category = \App\Models\Category::query()
            ->where(function ($q) {
                $q->where('name', 'like', '%clips%')
                    ->orWhere('type', 'clip');
            })
            ->first();

        if ($category) {
            $categoryCount = (clone $query)->where('category_id', $category->id)->count();
            if ($categoryCount > 0) {
                $query->where('category_id', $category->id);
            }
        }

        $columns = ['id', 'category_id', 'created_at'];
        if (Schema::hasColumn('videos', 'play_count')) {
            $columns[] = 'play_count';
        }
        if (Schema::hasColumn('videos', 'trending_score')) {
            $columns[] = 'trending_score';
        }

        $clips = $query->get($columns);
        if ($clips->isEmpty()) {
            return [];
        }

        $watchedIds = collect();
        $categoryBoost = collect();

        if ($user) {
            $watchedIds = WatchHistory::where('user_id', $user->id)->pluck('video_id');

            $categoryBoost = WatchHistory::where('watch_histories.user_id', $user->id)
                ->join('videos', 'videos.id', '=', 'watch_histories.video_id')
                ->whereNotNull('videos.category_id')
                ->orderByDesc('watch_histories.updated_at')
                ->limit(50)
                ->pluck('videos.category_id')
                ->filter()
                ->countBy()
                ->sortDesc()
                ->keys()
                ->take(3);
        }

        $scored = $clips->map(function (Video $clip) use ($watchedIds, $categoryBoost) {
            $trending = (int) ($clip->trending_score ?? 0);
            $plays = (int) ($clip->play_count ?? 0);
            $score = ($trending * 1000) + $plays;

            if ($categoryBoost->contains($clip->category_id)) {
                $score += 500;
            }
            if ($watchedIds->contains($clip->id)) {
                $score -= 10_000;
            }

            return [
                'id' => (int) $clip->id,
                'score' => $score,
                'created_at' => $clip->created_at?->getTimestamp() ?? 0,
            ];
        });

        return $scored
            ->sort(function ($a, $b) {
                if ($a['score'] !== $b['score']) {
                    return $b['score'] <=> $a['score'];
                }

                return $b['created_at'] <=> $a['created_at'];
            })
            ->pluck('id')
            ->take($this->maxIds())
            ->values()
            ->all();
    }

    /**
     * @return list<int>
     */
    public function precompute(?int $userId): array
    {
        $user = $userId ? User::find($userId) : null;
        $ids = $this->rankClipIds($user);

        Cache::put(self::cacheKey($userId), [
            'ids' => $ids,
            'computed_at' => now()->toIso8601String(),
        ], $this->ttlSeconds());

        return $ids;
    }

    /**
     * Queue guest + one batch of active users (round-robin cursor).
     *
     * @return int Number of jobs dispatched
     */
    public function dispatchBatchedPrecompute(): int
    {
        $dispatched = 0;

        PrecomputeClipsFeedJob::dispatch(null);
        $dispatched++;

        $userIds = $this->activeUserIds();
        if ($userIds === []) {
            return $dispatched;
        }

        $batchSize = $this->schedulerBatchSize();
        $total = count($userIds);
        $cursor = (int) Cache::get(self::BATCH_CURSOR_KEY, 0);
        $cursor = $cursor % $total;

        $batch = [];
        for ($i = 0; $i < $batchSize; $i++) {
            $batch[] = $userIds[($cursor + $i) % $total];
        }

        foreach (array_unique($batch) as $userId) {
            PrecomputeClipsFeedJob::dispatch($userId);
            $dispatched++;
        }

        Cache::put(self::BATCH_CURSOR_KEY, ($cursor + $batchSize) % $total, 86_400);

        return $dispatched;
    }

    /**
     * @return list<int>|null
     */
    public function getCachedIds(?int $userId): ?array
    {
        $payload = Cache::get(self::cacheKey($userId));
        if (! is_array($payload) || ! isset($payload['ids']) || ! is_array($payload['ids'])) {
            return null;
        }

        $ids = array_values(array_map('intval', $payload['ids']));

        return $ids === [] ? null : $ids;
    }

    public function forget(?int $userId): void
    {
        Cache::forget(self::cacheKey($userId));
    }

    public function forgetGuest(): void
    {
        $this->forget(null);
    }

    /**
     * User IDs to pre-warm (recent watch or playback activity).
     *
     * @return list<int>
     */
    public function activeUserIds(): array
    {
        $since = now()->subDays($this->activeUserDays());

        $fromHistory = WatchHistory::query()
            ->where('updated_at', '>=', $since)
            ->distinct()
            ->pluck('user_id');

        $fromEvents = \App\Models\PlaybackEvent::query()
            ->whereNotNull('user_id')
            ->where('created_at', '>=', $since)
            ->distinct()
            ->pluck('user_id');

        return $fromHistory
            ->merge($fromEvents)
            ->filter()
            ->map(fn ($id) => (int) $id)
            ->unique()
            ->sort()
            ->values()
            ->all();
    }
}
