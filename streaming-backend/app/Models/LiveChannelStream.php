<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * HLS mirror / backup for a live channel. Priority 1 is preferred after the
 * channel's primary stream_url. YouTube channels do not use this table.
 */
class LiveChannelStream extends Model
{
    use HasFactory;

    protected $guarded = [];

    protected function casts(): array
    {
        return [
            'is_active' => 'boolean',
            'priority' => 'integer',
        ];
    }

    public function liveChannel(): BelongsTo
    {
        return $this->belongsTo(LiveChannel::class);
    }
}
