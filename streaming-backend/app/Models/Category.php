<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Category extends Model
{
    use HasFactory;

    /**
     * The attributes that aren't mass-assignable.
     *
     * @var array<string>|bool
     */
    protected $guarded = [];

    /**
     * Get all of the videos associated with this category.
     * This allows your API to eager-load movies or series nested under a specific row.
     */
    public function videos(): HasMany
    {
        return $this->hasMany(Video::class);
    }
}