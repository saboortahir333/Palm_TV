<?php

namespace App\Services\Gateway;

use App\Models\LiveChannel;
use App\Models\PlaybackEvent;
use App\Models\Video;
use App\Services\CatalogCache;
use App\Services\Gateway\Concerns\DiscoversVideos;
use Illuminate\Support\Facades\Schema;

/**
 * Discovery search with Redis cache-aside for video results.
 */
class SearchService
{
    use DiscoversVideos;

    /**
     * @return array{videos: \Illuminate\Support\Collection, live_channels: array<int, array<string, mixed>>}
     */
    public function search(string $query, $user): array
    {
        if ($query === '') {
            return [
                'videos' => collect(),
                'live_channels' => [],
            ];
        }

        $cacheKey = CatalogCache::searchKey($query);

        $videos = CacheAside::remember($cacheKey, CatalogCache::SEARCH_TTL_SECONDS, function () use ($query) {
            $builder = Video::query()->where('is_active', true);

            $driver = Schema::getConnection()->getDriverName();
            if ($driver === 'mysql' && mb_strlen($query) >= 2) {
                try {
                    $builder->whereRaw(
                        'MATCH(title, description) AGAINST(? IN BOOLEAN MODE)',
                        [$this->toBooleanFulltext($query)]
                    );
                } catch (\Throwable) {
                    $builder->where(function ($q) use ($query) {
                        $q->where('title', 'like', "%{$query}%")
                            ->orWhere('description', 'like', "%{$query}%");
                    });
                }
            } else {
                $builder->where(function ($q) use ($query) {
                    $q->where('title', 'like', "%{$query}%")
                        ->orWhere('description', 'like', "%{$query}%");
                });
            }

            return $builder->limit(40)->get($this->discoveryColumns())
                ->map(fn (Video $v) => $this->toDiscoveryArray($v))
                ->all();
        });

        $liveChannels = LiveChannel::query()
            ->active()
            ->hlsOnly()
            ->where(function ($q) use ($query) {
                $q->where('name', 'like', "%{$query}%")
                    ->orWhere('slug', 'like', "%{$query}%")
                    ->orWhere('category', 'like', "%{$query}%")
                    ->orWhere('description', 'like', "%{$query}%");
            })
            ->orderByDesc('is_featured')
            ->orderBy('name')
            ->limit(20)
            ->get()
            ->map(fn (LiveChannel $channel) => $channel->toListingArray())
            ->values()
            ->all();

        if ($user && mb_strlen($query) >= 2) {
            try {
                PlaybackEvent::create([
                    'user_id' => $user->id,
                    'video_id' => null,
                    'event_type' => 'search_query',
                    'meta' => ['q' => mb_substr($query, 0, 120)],
                ]);
            } catch (\Throwable) {
                //
            }
        }

        $videos = collect($videos)
            ->map(fn ($v) => $this->sanitizeVideoPayload($v, $user, discovery: true))
            ->values();

        return [
            'videos' => $videos,
            'live_channels' => $liveChannels,
        ];
    }

    private function toBooleanFulltext(string $query): string
    {
        $terms = preg_split('/\s+/', $query, -1, PREG_SPLIT_NO_EMPTY) ?: [];
        $parts = [];
        foreach ($terms as $term) {
            $clean = preg_replace('/[^\p{L}\p{N}_-]+/u', '', $term);
            if ($clean === null || $clean === '') {
                continue;
            }
            $parts[] = '+'.$clean.'*';
        }

        return $parts !== [] ? implode(' ', $parts) : $query;
    }
}
