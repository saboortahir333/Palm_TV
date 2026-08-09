<?php

namespace Database\Seeders;

use App\Models\AdSetting;
use Illuminate\Database\Seeder;

class AdSettingSeeder extends Seeder
{
    public function run(): void
    {
        AdSetting::updateOrCreate(
            ['platform' => 'android'],
            [
                'admob_app_id' => 'ca-app-pub-2176826903948419~7631744860',
                'app_open_id' => 'ca-app-pub-2176826903948419/1857150338',
                'banner_id' => 'ca-app-pub-2176826903948419/3804656823',
                'interstitial_id' => 'ca-app-pub-2176826903948419/8460006140',
                'rewarded_id' => 'ca-app-pub-2176826903948419/7384809180',
                'app_open_enabled' => true,
                'banner_enabled' => true,
                'interstitial_enabled' => true,
                'rewarded_enabled' => true,
                'interstitial_probability' => 100,
                'interstitial_interval' => 45,
            ]
        );

        // iOS units not created yet — keep row so API shape is stable.
        AdSetting::updateOrCreate(
            ['platform' => 'ios'],
            [
                'admob_app_id' => '',
                'app_open_id' => '',
                'banner_id' => '',
                'interstitial_id' => '',
                'rewarded_id' => '',
                'app_open_enabled' => false,
                'banner_enabled' => false,
                'interstitial_enabled' => false,
                'rewarded_enabled' => false,
                'interstitial_probability' => 100,
                'interstitial_interval' => 45,
            ]
        );
    }
}
