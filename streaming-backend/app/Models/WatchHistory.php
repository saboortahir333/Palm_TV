<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class WatchHistory extends Model
{
    protected $fillable = ['user_id', 'video_id', 'episode_id', 'position_seconds'];

    protected function casts(): array
    {
        return [
            'position_seconds' => 'integer',
            'episode_id' => 'integer',
        ];
    }

    public function video()
    {
        return $this->belongsTo(Video::class);
    }

    public function episode()
    {
        return $this->belongsTo(Episode::class);
    }
}
