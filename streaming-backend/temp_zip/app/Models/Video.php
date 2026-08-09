<?php

namespace App\Models;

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
}