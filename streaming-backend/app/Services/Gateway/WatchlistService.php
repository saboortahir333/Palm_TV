<?php

namespace App\Services\Gateway;

use App\Models\Episode;
use App\Models\Favorite;
use App\Models\UserDownload;
use App\Models\Video;
use App\Models\WatchHistory;
use App\Services\Gateway\Concerns\DiscoversVideos;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Schema;

/**
 * Watchlist / favorites / history / downloads — personalized; not shared in Redis.
 */
class WatchlistService
{
    use DiscoversVideos;

    private const MAX_DOWNLOADS_PER_USER = 500;

    public function getFavorites(Request $request): array
    {
        $favorites = Favorite::where('user_id', $request->user()->id)
            ->with([
                'video' => function ($q) {
                    $q->select($this->discoveryColumns());
                },
                'liveChannel',
            ])
            ->latest()
            ->limit(100)
            ->get(['id', 'user_id', 'video_id', 'live_channel_id', 'created_at', 'updated_at']);

        $user = $request->user();
        $data = $favorites->map(function ($fav) use ($user) {
            $video = $fav->video;
            if ($video) {
                $video = $this->sanitizeVideo($video, $user);
            }

            $liveChannel = $fav->liveChannel;
            $livePayload = $liveChannel && $liveChannel->is_active && ! $liveChannel->isYoutube()
                ? $liveChannel->toListingArray()
                : null;

            return [
                'id' => $fav->id,
                'user_id' => $fav->user_id,
                'video_id' => $fav->video_id,
                'live_channel_id' => $fav->live_channel_id,
                'created_at' => $fav->created_at,
                'updated_at' => $fav->updated_at,
                'video' => $video,
                'live_channel' => $livePayload,
            ];
        })->values();

        return ['success' => true, 'data' => $data];
    }

    /**
     * @return array{success: bool, message?: string, is_favorite?: bool}
     */
    public function toggleFavorite(Request $request): array
    {
        $validated = $request->validate([
            'video_id' => 'nullable|integer|exists:videos,id',
            'live_channel_id' => 'nullable|integer|exists:live_channels,id',
        ]);

        $videoId = isset($validated['video_id']) ? (int) $validated['video_id'] : null;
        $liveChannelId = isset($validated['live_channel_id'])
            ? (int) $validated['live_channel_id']
            : null;

        if (($videoId === null && $liveChannelId === null)
            || ($videoId !== null && $liveChannelId !== null)
        ) {
            return [
                'success' => false,
                'message' => 'Provide exactly one of video_id or live_channel_id.',
                'status' => 422,
            ];
        }

        $userId = $request->user()->id;

        if ($liveChannelId !== null) {
            $favorite = Favorite::where('user_id', $userId)
                ->where('live_channel_id', $liveChannelId)
                ->first();

            if ($favorite) {
                $favorite->delete();

                return [
                    'success' => true,
                    'message' => 'Removed from favorites',
                    'is_favorite' => false,
                ];
            }

            Favorite::create([
                'user_id' => $userId,
                'live_channel_id' => $liveChannelId,
                'video_id' => null,
            ]);

            return [
                'success' => true,
                'message' => 'Added to favorites',
                'is_favorite' => true,
            ];
        }

        $favorite = Favorite::where('user_id', $userId)
            ->where('video_id', $videoId)
            ->first();

        if ($favorite) {
            $favorite->delete();

            return [
                'success' => true,
                'message' => 'Removed from favorites',
                'is_favorite' => false,
            ];
        }

        Favorite::create([
            'user_id' => $userId,
            'video_id' => $videoId,
        ]);

        return [
            'success' => true,
            'message' => 'Added to favorites',
            'is_favorite' => true,
        ];
    }

    public function getDownloads(Request $request): array
    {
        $user = $request->user();

        $downloads = UserDownload::where('user_id', $user->id)
            ->with(['video' => function ($q) {
                $q->select($this->discoveryColumns());
            }])
            ->latest('updated_at')
            ->limit(self::MAX_DOWNLOADS_PER_USER)
            ->get(['id', 'user_id', 'video_id', 'created_at', 'updated_at']);

        $data = $downloads->map(function ($row) use ($user) {
            $video = $row->video;
            if ($video) {
                $video = $this->sanitizeVideo($video, $user);
            }

            return [
                'id' => $row->id,
                'user_id' => $row->user_id,
                'video_id' => $row->video_id,
                'created_at' => optional($row->created_at)?->toIso8601String(),
                'updated_at' => optional($row->updated_at)?->toIso8601String(),
                'video' => $video,
            ];
        })->filter(function ($row) {
            return ! empty($row['video']);
        })->values();

        return ['success' => true, 'data' => $data];
    }

    /**
     * @return array{success: bool, data?: mixed, message?: string, status?: int}
     */
    public function registerDownload(Request $request): array
    {
        $validated = $request->validate([
            'video_id' => 'required|integer|exists:videos,id',
        ]);

        $userId = $request->user()->id;
        $videoId = (int) $validated['video_id'];

        $existing = UserDownload::where('user_id', $userId)
            ->where('video_id', $videoId)
            ->first();

        if ($existing) {
            $existing->touch();

            return ['success' => true, 'data' => $existing];
        }

        $count = UserDownload::where('user_id', $userId)->count();
        if ($count >= self::MAX_DOWNLOADS_PER_USER) {
            return [
                'success' => false,
                'message' => 'Download limit reached. Remove a title before adding another.',
                'status' => 422,
            ];
        }

        $download = UserDownload::create([
            'user_id' => $userId,
            'video_id' => $videoId,
        ]);

        return ['success' => true, 'data' => $download];
    }

    public function unregisterDownload(Request $request, int $videoId): array
    {
        UserDownload::where('user_id', $request->user()->id)
            ->where('video_id', $videoId)
            ->delete();

        return ['success' => true, 'message' => 'Removed from downloads'];
    }

    public function getWatchHistory(Request $request): array
    {
        $user = $request->user();

        $historyQuery = WatchHistory::where('user_id', $user->id)
            ->where('updated_at', '>=', now()->subDay())
            ->with(['video' => function ($q) {
                $q->select($this->discoveryColumns());
            }]);

        if (Schema::hasColumn('watch_histories', 'episode_id')) {
            $historyQuery->with(['episode' => function ($q) {
                $q->select([
                    'id',
                    'video_id',
                    'season_number',
                    'episode_number',
                    'title',
                    'description',
                    'duration',
                    'thumbnail_path',
                    'video_url',
                ]);
            }]);
        }

        $history = $historyQuery
            ->latest('updated_at')
            ->limit(50)
            ->get();

        $data = $history->map(function ($row) use ($user) {
            $video = $row->video;
            if ($video) {
                $video = $this->sanitizeVideo($video, $user);
            }

            $episodeId = (int) ($row->episode_id ?? 0);
            $episode = null;
            if ($episodeId > 0 && $row->relationLoaded('episode') && $row->episode) {
                $ep = $row->episode;
                $episode = [
                    'id' => $ep->id,
                    'video_id' => $ep->video_id,
                    'season_number' => $ep->season_number,
                    'episode_number' => $ep->episode_number,
                    'title' => $ep->title,
                    'description' => $ep->description,
                    'duration' => $ep->duration,
                    'thumbnail_path' => $ep->thumbnail_path,
                    'thumbnail_url' => $ep->thumbnail_path,
                ];
            }

            $displayVideo = null;
            if ($video) {
                $videoArr = $video instanceof Video ? $video->toArray() : (array) $video;
                if ($episode) {
                    $seriesTitle = $videoArr['title'] ?? 'Series';
                    $videoArr['title'] = sprintf(
                        '%s — S%d:E%d %s',
                        $seriesTitle,
                        (int) $episode['season_number'],
                        (int) $episode['episode_number'],
                        $episode['title'] ?? 'Episode'
                    );
                    if (! empty($episode['duration'])) {
                        $videoArr['duration'] = $episode['duration'];
                    }
                    if (! empty($episode['thumbnail_path']) || ! empty($episode['thumbnail_url'])) {
                        $videoArr['thumbnail_path'] = $episode['thumbnail_url'] ?? $episode['thumbnail_path'];
                    }
                    $videoArr['video_type'] = 'episode';
                }
                $displayVideo = $videoArr;
            }

            return [
                'id' => $row->id,
                'user_id' => $row->user_id,
                'video_id' => $row->video_id,
                'episode_id' => $episodeId > 0 ? $episodeId : null,
                'position_seconds' => $row->position_seconds ?? 0,
                'updated_at' => optional($row->updated_at)?->toIso8601String(),
                'created_at' => optional($row->created_at)?->toIso8601String(),
                'episode' => $episode,
                'video' => $displayVideo,
            ];
        })->filter(function ($row) {
            return ! empty($row['video']);
        })->values();

        return ['success' => true, 'data' => $data];
    }

    /**
     * @return array{success: bool, data?: mixed, message?: string, status?: int}
     */
    public function updateWatchHistory(Request $request): array
    {
        $validated = $request->validate([
            'video_id' => 'required|integer|exists:videos,id',
            'episode_id' => 'nullable|integer|exists:episodes,id',
            'position_seconds' => 'sometimes|integer|min:0',
        ]);

        $userId = $request->user()->id;
        $videoId = (int) $validated['video_id'];
        $episodeId = (int) ($validated['episode_id'] ?? 0);
        $position = (int) ($validated['position_seconds'] ?? 0);

        if ($episodeId > 0) {
            $belongs = Episode::where('id', $episodeId)
                ->where('video_id', $videoId)
                ->exists();
            if (! $belongs) {
                return [
                    'success' => false,
                    'message' => 'Episode does not belong to this series.',
                    'status' => 422,
                ];
            }
        }

        $keys = [
            'user_id' => $userId,
            'video_id' => $videoId,
        ];
        $values = [
            'position_seconds' => max(0, $position),
        ];

        if (Schema::hasColumn('watch_histories', 'episode_id')) {
            $keys['episode_id'] = $episodeId;
            $values['episode_id'] = $episodeId;
        }

        $history = WatchHistory::updateOrCreate($keys, $values);
        $history->touch();

        return ['success' => true, 'data' => $history];
    }
}
