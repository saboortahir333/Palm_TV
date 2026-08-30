<?php

namespace App\Models;

use App\Services\CatalogCache;
use Illuminate\Database\Eloquent\Model;

class AdSetting extends Model
{
    protected $table = 'ad_settings';

    /**
     * Production table may predate Laravel timestamps.
     * Prefer adding created_at/updated_at via SQL; until then keep this false.
     */
    public $timestamps = false;

    protected $fillable = [
        'platform',
        'admob_app_id',
        'app_open_id',
        'banner_id',
        'interstitial_id',
        'rewarded_id',
        'app_open_enabled',
        'banner_enabled',
        'interstitial_enabled',
        'rewarded_enabled',
        'interstitial_probability',
        'interstitial_interval',
    ];

    protected function casts(): array
    {
        return [
            'app_open_enabled' => 'boolean',
            'banner_enabled' => 'boolean',
            'interstitial_enabled' => 'boolean',
            'rewarded_enabled' => 'boolean',
            'interstitial_probability' => 'integer',
            'interstitial_interval' => 'integer',
        ];
    }

    protected static function booted(): void
    {
        $bust = function () {
            CatalogCache::forgetAdsConfig();
        };

        static::saved($bust);
        static::deleted($bust);
    }
}
