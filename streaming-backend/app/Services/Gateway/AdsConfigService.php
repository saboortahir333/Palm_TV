<?php

namespace App\Services\Gateway;

use App\Models\AdSetting;
use App\Services\CatalogCache;

/**
 * Public AdMob config with Redis cache-aside.
 */
class AdsConfigService
{
    /**
     * @return array{android: array|null, ios: array|null}
     */
    public function config(): array
    {
        return CacheAside::remember(
            CatalogCache::ADS_CONFIG_KEY,
            CatalogCache::ADS_TTL_SECONDS,
            function () {
                $rows = AdSetting::query()
                    ->whereIn('platform', ['android', 'ios'])
                    ->get()
                    ->keyBy('platform');

                return [
                    'android' => $this->formatPlatform($rows->get('android')),
                    'ios' => $this->formatPlatform($rows->get('ios')),
                ];
            }
        );
    }

    private function formatPlatform(?AdSetting $row): ?array
    {
        if ($row === null) {
            return null;
        }

        return [
            'platform' => $row->platform,
            'admob_app_id' => trim((string) ($row->admob_app_id ?? '')),
            'app_open_id' => trim((string) ($row->app_open_id ?? '')),
            'banner_id' => trim((string) ($row->banner_id ?? '')),
            'interstitial_id' => trim((string) ($row->interstitial_id ?? '')),
            'rewarded_id' => trim((string) ($row->rewarded_id ?? '')),
            'app_open_enabled' => (bool) $row->app_open_enabled,
            'banner_enabled' => (bool) $row->banner_enabled,
            'interstitial_enabled' => (bool) $row->interstitial_enabled,
            'rewarded_enabled' => (bool) $row->rewarded_enabled,
            'interstitial_probability' => (int) $row->interstitial_probability,
            'interstitial_interval' => (int) $row->interstitial_interval,
        ];
    }
}
