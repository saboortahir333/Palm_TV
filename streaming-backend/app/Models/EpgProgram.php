<?php

namespace App\Models;

use App\Services\CatalogCache;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class EpgProgram extends Model
{
    protected $fillable = [
        'live_channel_id',
        'title',
        'description',
        'start_at',
        'end_at',
    ];

    protected function casts(): array
    {
        return [
            'start_at' => 'datetime',
            'end_at' => 'datetime',
        ];
    }

    protected static function booted(): void
    {
        $bust = function () {
            CatalogCache::flushLive();
        };

        static::saved($bust);
        static::deleted($bust);
    }

    public function liveChannel(): BelongsTo
    {
        return $this->belongsTo(LiveChannel::class);
    }

    public function scopeForChannel(Builder $query, int $channelId): Builder
    {
        return $query->where('live_channel_id', $channelId);
    }

    public function scopeOnDate(Builder $query, string $date): Builder
    {
        $start = \Carbon\Carbon::parse($date)->startOfDay();
        $end = (clone $start)->endOfDay();

        return $query
            ->where('start_at', '<', $end)
            ->where('end_at', '>', $start);
    }

    public function scopeCurrent(Builder $query, $at = null): Builder
    {
        $at = $at ?? now();

        return $query
            ->where('start_at', '<=', $at)
            ->where('end_at', '>', $at);
    }

    /**
     * @return array<string, mixed>
     */
    public function toApiArray(): array
    {
        return [
            'id' => $this->id,
            'title' => $this->title,
            'description' => $this->description,
            'start_at' => optional($this->start_at)?->toIso8601String(),
            'end_at' => optional($this->end_at)?->toIso8601String(),
        ];
    }
}
