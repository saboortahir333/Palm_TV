<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Stream extends Model
{
    use HasFactory;

    /**
     * The attributes that aren't mass-assignable.
     *
     * @var array<string>|bool
     */
    protected $guarded = [];

    /**
     * Get the video asset that owns this specific stream track/mirror.
     */
    public function video(): BelongsTo
    {
        return $this->belongsTo(Video::class);
    }
}