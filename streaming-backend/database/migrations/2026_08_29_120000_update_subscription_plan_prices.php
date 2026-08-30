<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    private const PRICES = [
        'palm_tv_monthly_basic' => 2.00,
        'palm_tv_monthly_standard' => 4.00,
        'palm_tv_monthly_premium' => 6.00,
    ];

    public function up(): void
    {
        foreach (self::PRICES as $productId => $price) {
            DB::table('subscriptions')
                ->where('play_product_id', $productId)
                ->update(['price' => $price]);
        }
    }

    public function down(): void
    {
        $previous = [
            'palm_tv_monthly_basic' => 2.99,
            'palm_tv_monthly_standard' => 5.99,
            'palm_tv_monthly_premium' => 9.99,
        ];

        foreach ($previous as $productId => $price) {
            DB::table('subscriptions')
                ->where('play_product_id', $productId)
                ->update(['price' => $price]);
        }
    }
};
