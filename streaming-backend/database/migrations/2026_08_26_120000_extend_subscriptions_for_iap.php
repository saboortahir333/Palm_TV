<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('subscriptions', function (Blueprint $table) {
            $table->string('tier_key')->nullable()->after('name')->index();
            $table->string('play_product_id')->nullable()->after('tier_key')->unique();
            $table->string('description')->nullable()->after('play_product_id');
            $table->string('max_quality')->default('720p')->after('duration_days');
            $table->boolean('ad_free')->default(false)->after('max_quality');
            $table->unsignedTinyInteger('concurrent_screens')->default(1)->after('ad_free');
            $table->boolean('downloads_enabled')->default(false)->after('concurrent_screens');
            $table->unsignedInteger('sort_order')->default(0)->after('is_active');
            $table->json('features')->nullable()->after('sort_order');
        });

        Schema::table('users', function (Blueprint $table) {
            $table->string('subscription_tier')->nullable()->after('subscription_id');
            // 512 chars covers Google Play purchase tokens; unique prevents reuse across accounts.
            $table->string('google_purchase_token', 512)->nullable()->unique()->after('subscription_expires_at');
        });

        Schema::table('payments', function (Blueprint $table) {
            $table->string('purchase_token')->nullable()->after('transaction_id')->index();
            $table->string('play_product_id')->nullable()->after('purchase_token');
            $table->string('play_order_id')->nullable()->after('play_product_id');
            $table->string('platform')->nullable()->after('play_order_id');
        });
    }

    public function down(): void
    {
        Schema::table('payments', function (Blueprint $table) {
            $table->dropColumn(['purchase_token', 'play_product_id', 'play_order_id', 'platform']);
        });

        Schema::table('users', function (Blueprint $table) {
            $table->dropUnique(['google_purchase_token']);
            $table->dropColumn(['subscription_tier', 'google_purchase_token']);
        });

        Schema::table('subscriptions', function (Blueprint $table) {
            $table->dropColumn([
                'tier_key',
                'play_product_id',
                'description',
                'max_quality',
                'ad_free',
                'concurrent_screens',
                'downloads_enabled',
                'sort_order',
                'features',
            ]);
        });
    }
};
