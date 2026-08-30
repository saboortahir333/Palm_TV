<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Subscription extends Model
{
    use HasFactory;

    protected $fillable = [
        'name',
        'tier_key',
        'play_product_id',
        'description',
        'price',
        'duration_days',
        'max_quality',
        'ad_free',
        'concurrent_screens',
        'downloads_enabled',
        'is_active',
        'sort_order',
        'features',
    ];

    protected function casts(): array
    {
        return [
            'price' => 'decimal:2',
            'ad_free' => 'boolean',
            'downloads_enabled' => 'boolean',
            'is_active' => 'boolean',
            'features' => 'array',
        ];
    }

    public function toApiArray(): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'tier_key' => $this->tier_key,
            'play_product_id' => $this->play_product_id,
            'description' => $this->description,
            'price' => (float) $this->price,
            'currency' => 'USD',
            'duration_days' => $this->duration_days,
            'max_quality' => $this->max_quality,
            'ad_free' => (bool) $this->ad_free,
            'concurrent_screens' => (int) $this->concurrent_screens,
            'downloads_enabled' => (bool) $this->downloads_enabled,
            'features' => $this->features ?? [],
            'sort_order' => (int) $this->sort_order,
        ];
    }
}
