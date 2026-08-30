<?php

namespace App\Models;

use App\Services\CatalogCache;
use App\Support\PlayableMediaUrl;
use App\Support\ThumbnailUrl;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Video extends Model
{
    use HasFactory;

    /**
     * The attributes that aren't mass-assignable.
     *
     * @var array<string>|bool
     */
    protected $guarded = [];

    /**
     * Append computed URLs for the mobile API.
     *
     * @var list<string>
     */
    protected $appends = ['playable_url'];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'is_featured' => 'boolean',
            'is_active' => 'boolean',
            'is_premium' => 'boolean',
            'play_count' => 'integer',
            'trending_score' => 'integer',
            'duration' => 'integer',
        ];
    }
    /**
     * Poster/thumbnail URL with known-broken hosts/paths corrected.
     */
    public function getThumbnailPathAttribute(?string $value): ?string
    {
        return ThumbnailUrl::normalize($value);
    }

    /**
     * Absolute URL the mobile player can open (full CDN URL or storage path).
     */
    public function getPlayableUrlAttribute(): ?string
    {
        $url = $this->attributes['video_url'] ?? null;
        if (!$url) {
            return null;
        }

        $url = PlayableMediaUrl::normalize($url) ?? $url;

        if (str_starts_with($url, 'http://') || str_starts_with($url, 'https://')) {
            return $url;
        }

        // Relative / uploaded paths live under public storage
        $clean = ltrim($url, '/');
        if (!str_starts_with($clean, 'storage/')) {
            $clean = 'storage/' . $clean;
        }

        return url($clean);
    }

    /**
     * Get the category that owns the video asset.
     */
    public function category(): BelongsTo
    {
        return $this->belongsTo(Category::class);
    }

    /**
     * Get all streaming source mirrors/resolutions associated with this video.
     * Ordered by fallback priority out of the box.
     */
    public function streams(): HasMany
    {
        return $this->hasMany(Stream::class)->orderBy('priority', 'asc');
    }

    /**
     * Get the episodes associated with this video if it is a TV series.
     */
    public function episodes(): HasMany
    {
        return $this->hasMany(Episode::class)
                    ->orderBy('season_number', 'asc')
                    ->orderBy('episode_number', 'asc');
    }

    /**
     * The "booted" method of the model.
     */
    protected static function booted(): void
    {
        static::created(function (Video $video) {
            CatalogCache::flushCatalog();

            if (in_array($video->video_type, ['clip', 'clips'], true)) {
                app(\App\Services\Gateway\ClipsFeedService::class)->forgetGuest();
            }

            if ($video->is_active) {
                \App\Jobs\SendNewContentNotification::dispatch(
                    'New Content Added!',
                    "Watch {$video->title} now on Palm TV.",
                    $video->thumbnail_path ? asset('storage/' . $video->thumbnail_path) : null
                );
            }
        });

        static::updated(function (Video $video) {
            CatalogCache::forgetVideoAndCatalog($video->id);

            if (in_array($video->video_type, ['clip', 'clips'], true)) {
                app(\App\Services\Gateway\ClipsFeedService::class)->forgetGuest();
            }
        });

        static::deleted(function (Video $video) {
            CatalogCache::forgetVideoAndCatalog($video->id);

            if (in_array($video->video_type, ['clip', 'clips'], true)) {
                app(\App\Services\Gateway\ClipsFeedService::class)->forgetGuest();
            }
        });
    }
}