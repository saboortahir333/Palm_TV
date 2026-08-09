<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PlaybackEvent extends Model
{
    protected $fillable = [
        'user_id',
        'video_id',
        'event_type',
        'position_seconds',
        'error_code',
        'meta',
    ];

    protected function casts(): array
    {
        return [
            'meta' => 'array',
            'position_seconds' => 'integer',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function video(): BelongsTo
    {
        return $this->belongsTo(Video::class);
    }
}
