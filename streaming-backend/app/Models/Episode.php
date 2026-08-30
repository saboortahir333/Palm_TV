<?php

namespace App\Models;

use App\Support\ThumbnailUrl;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Episode extends Model
{
    use HasFactory;

    protected $guarded = [];

    protected $appends = ['playable_url'];

    public function getThumbnailPathAttribute(?string $value): ?string
    {
        return ThumbnailUrl::normalize($value);
    }

    public function getPlayableUrlAttribute()
    {
        if ($this->video_path) {
            return url(\Illuminate\Support\Facades\Storage::url($this->video_path));
        }

        $url = $this->attributes['video_url'] ?? null;
        if (!$url) {
            return null;
        }

        if (str_starts_with($url, 'http://') || str_starts_with($url, 'https://')) {
            return $url;
        }

        $clean = ltrim($url, '/');
        if (!str_starts_with($clean, 'storage/')) {
            $clean = 'storage/' . $clean;
        }

        return url($clean);
    }

    public function video(): BelongsTo
    {
        return $this->belongsTo(Video::class);
    }

    /**
     * The "booted" method of the model.
     */
    protected static function booted(): void
    {
        static::created(function (Episode $episode) {
            \App\Jobs\SendNewContentNotification::dispatch(
                'New Episode Added!',
                "Watch Season {$episode->season_number} Episode {$episode->episode_number} now.",
                null
            );
        });
    }
}
