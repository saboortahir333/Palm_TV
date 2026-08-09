<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('ad_settings', function (Blueprint $table) {
            $table->id();
            $table->string('platform', 16)->unique(); // android | ios
            $table->string('admob_app_id')->nullable();
            $table->string('app_open_id')->nullable();
            $table->string('banner_id')->nullable();
            $table->string('interstitial_id')->nullable();
            $table->string('rewarded_id')->nullable();
            $table->boolean('app_open_enabled')->default(true);
            $table->boolean('banner_enabled')->default(true);
            $table->boolean('interstitial_enabled')->default(true);
            $table->boolean('rewarded_enabled')->default(true);
            // 0–100 chance to show when an interstitial opportunity fires
            $table->unsignedTinyInteger('interstitial_probability')->default(100);
            // Minimum seconds between interstitials
            $table->unsignedInteger('interstitial_interval')->default(45);
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('ad_settings');
    }
};
