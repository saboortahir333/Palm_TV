<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\AdSetting;
use Illuminate\Http\JsonResponse;

class AdsApiController extends Controller
{
    /**
     * Public ads config for the mobile app.
     * GET /api/v1/ads-config
     */
    public function config(): JsonResponse
    {
        $rows = AdSetting::query()
            ->whereIn('platform', ['android', 'ios'])
            ->get()
            ->keyBy('platform');

        $payload = [
            'android' => $this->formatPlatform($rows->get('android')),
            'ios' => $this->formatPlatform($rows->get('ios')),
        ];

        return response()->json([
            'status' => 'success',
            'data' => $payload,
        ]);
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
