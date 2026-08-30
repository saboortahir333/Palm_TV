<?php

namespace App\Services\Gateway\Concerns;

use App\Models\Video;
use Illuminate\Support\Facades\Schema;

trait DiscoversVideos
{
    /** Columns for home / search / category cards (no streams/episodes joins). */
    protected function discoveryColumns(): array
    {
        $cols = [
            'id',
            'title',
            'description',
            'thumbnail_path',
            'video_url',
            'video_type',
            'duration',
            'category_id',
            'is_premium',
            'is_featured',
            'is_active',
        ];
        if (Schema::hasColumn('videos', 'content_region')) {
            $cols[] = 'content_region';
        }
        if (Schema::hasColumn('videos', 'content_language')) {
            $cols[] = 'content_language';
        }
        if (Schema::hasColumn('videos', 'play_count')) {
            $cols[] = 'play_count';
        }
        if (Schema::hasColumn('videos', 'trending_score')) {
            $cols[] = 'trending_score';
        }

        return $cols;
    }

    protected function toDiscoveryArray(Video $video): array
    {
        $arr = $video->only($this->discoveryColumns());
        $arr['streams'] = [];
        $arr['episodes'] = [];
        $resolved = $this->resolveAbsoluteMediaUrl($video->video_url);
        $arr['playable_url'] = $resolved;
        $arr['video_url'] = $resolved;

        return $arr;
    }

    /**
     * Fully-resolved absolute URL for clip/reel playback (no client-side lookup).
     */
    protected function resolveAbsoluteMediaUrl(?string $raw): ?string
    {
        if ($raw === null || trim($raw) === '') {
            return null;
        }

        $raw = trim($raw);

        if (str_starts_with($raw, 'http://') || str_starts_with($raw, 'https://')) {
            return $raw;
        }

        $clean = ltrim($raw, '/');
        if (! str_starts_with($clean, 'storage/')) {
            $clean = 'storage/'.$clean;
        }

        return url($clean);
    }

    /**
     * Inline clip feed fields — every reel row must ship a ready-to-play URL.
     *
     * @param  array<string, mixed>  $row
     * @return array<string, mixed>
     */
    protected function withClipPlayUrl(array $row, Video $video): array
    {
        $resolved = $this->resolveAbsoluteMediaUrl($video->video_url);
        $row['clip_play_url'] = $resolved;
        $row['playable_url'] = $resolved;
        $row['video_url'] = $resolved;

        return $row;
    }

    /**
     * @param  \App\Models\Video|array  $video
     * @return \App\Models\Video|array
     */
    protected function sanitizeVideoPayload($video, $user, bool $discovery = false)
    {
        if ($video instanceof Video) {
            return $this->sanitizeVideo($video, $user);
        }

        if (! is_array($video)) {
            return $video;
        }

        if ($discovery) {
            $video['streams'] = [];
            $video['episodes'] = [];
        }

        $isPremium = (bool) ($video['is_premium'] ?? false);
        if ($isPremium && (! $user || ! $user->isPremium())) {
            $video['video_url'] = null;
            $video['playable_url'] = null;
            $video['clip_play_url'] = null;
            $video['streams'] = [];
            $video['is_locked'] = true;
        } elseif (! $discovery) {
            $video['streams'] = $this->normalizeStreamList($video['streams'] ?? []);
        }

        return $video;
    }

    protected function sanitizeVideo($video, $user)
    {
        if ($video && $video->is_premium) {
            if (! $user || ! $user->isPremium()) {
                $video->video_url = null;
                $video->setAttribute('playable_url', null);
                $video->setRelation('streams', collect());
                $video->is_locked = true;
            }
        }

        if ($video && $video->relationLoaded('streams')) {
            $video->streams->transform(function ($stream) {
                $raw = $stream->url ?? null;
                if ($raw && ! str_starts_with($raw, 'http://') && ! str_starts_with($raw, 'https://')) {
                    $clean = ltrim($raw, '/');
                    if (! str_starts_with($clean, 'storage/')) {
                        $clean = 'storage/'.$clean;
                    }
                    $stream->url = url($clean);
                }

                return $stream;
            });
        }

        return $video;
    }

    protected function normalizeStreamList(array $streams): array
    {
        usort($streams, function ($a, $b) {
            return ((int) ($a['priority'] ?? 99)) <=> ((int) ($b['priority'] ?? 99));
        });

        return array_map(function ($stream) {
            $raw = $stream['url'] ?? null;
            if ($raw && ! str_starts_with($raw, 'http://') && ! str_starts_with($raw, 'https://')) {
                $clean = ltrim($raw, '/');
                if (! str_starts_with($clean, 'storage/')) {
                    $clean = 'storage/'.$clean;
                }
                $stream['url'] = url($clean);
            }

            return $stream;
        }, $streams);
    }
}
