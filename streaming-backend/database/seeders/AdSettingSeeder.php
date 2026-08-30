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
                'admob_app_id' => 'ca-app-pub-9928693533667095~5713853454',
                'app_open_id' => 'ca-app-pub-9928693533667095/4728074842',
                'banner_id' => 'ca-app-pub-9928693533667095/7677671812',
                'interstitial_id' => 'ca-app-pub-9928693533667095/4740517289',
                'rewarded_id' => 'ca-app-pub-9928693533667095/6983537243',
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
