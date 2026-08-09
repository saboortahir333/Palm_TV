<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Favorite extends Model
{
    protected $fillable = ['user_id', 'video_id', 'live_channel_id'];

    public function video(): BelongsTo
    {
        return $this->belongsTo(Video::class);
    }

    public function liveChannel(): BelongsTo
    {
        return $this->belongsTo(LiveChannel::class);
    }
}
