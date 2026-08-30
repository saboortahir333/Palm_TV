<?php

namespace Database\Seeders;

use App\Models\Subscription;
use Illuminate\Database\Seeder;

class SubscriptionPlanSeeder extends Seeder
{
    public function run(): void
    {
        $plans = [
            [
                'name' => 'Basic',
                'tier_key' => 'basic',
                'play_product_id' => 'palm_tv_monthly_basic',
                'description' => '720p HD streaming with ads on Live TV',
                'price' => 2.00,
                'duration_days' => 30,
                'max_quality' => '720p',
                'ad_free' => false,
                'concurrent_screens' => 1,
                'downloads_enabled' => false,
                'is_active' => true,
                'sort_order' => 1,
                'features' => [
                    'Video quality up to 720p HD',
                    'Full VOD library',
                    'Live TV with ads',
                    '1 screen at a time',
                ],
            ],
            [
                'name' => 'Standard',
                'tier_key' => 'standard',
                'play_product_id' => 'palm_tv_monthly_standard',
                'description' => '1080p Full HD with ads on Live TV',
                'price' => 4.00,
                'duration_days' => 30,
                'max_quality' => '1080p',
                'ad_free' => false,
                'concurrent_screens' => 2,
                'downloads_enabled' => false,
                'is_active' => true,
                'sort_order' => 2,
                'features' => [
                    'Video quality up to 1080p Full HD',
                    'Full VOD library',
                    'Live TV with ads',
                    '2 screens at a time',
                ],
            ],
            [
                'name' => 'Premium',
                'tier_key' => 'premium',
                'play_product_id' => 'palm_tv_monthly_premium',
                'description' => '1080p Full HD + ad-free Live TV',
                'price' => 6.00,
                'duration_days' => 30,
                'max_quality' => '1080p',
                'ad_free' => true,
                'concurrent_screens' => 2,
                'downloads_enabled' => true,
                'is_active' => true,
                'sort_order' => 3,
                'features' => [
                    'Video quality up to 1080p Full HD',
                    'Ad-free Live TV',
                    'Full VOD library',
                    'Offline downloads',
                    '2 screens at a time',
                ],
            ],
        ];

        foreach ($plans as $plan) {
            Subscription::updateOrCreate(
                ['play_product_id' => $plan['play_product_id']],
                $plan
            );
        }
    }
};
