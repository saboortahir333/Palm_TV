<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            if (!Schema::hasColumn('users', 'play_product_id')) {
                $table->string('play_product_id')->nullable()->after('google_purchase_token');
            }
            if (!Schema::hasColumn('users', 'play_order_id')) {
                $table->string('play_order_id')->nullable()->after('play_product_id');
            }
            if (!Schema::hasColumn('users', 'play_acknowledged_at')) {
                $table->timestamp('play_acknowledged_at')->nullable()->after('play_order_id');
            }
            if (!Schema::hasColumn('users', 'subscription_status')) {
                $table->string('subscription_status', 32)
                    ->nullable()
                    ->default('none')
                    ->after('play_acknowledged_at')
                    ->index();
            }
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn([
                'play_product_id',
                'play_order_id',
                'play_acknowledged_at',
                'subscription_status',
            ]);
        });
    }
};
