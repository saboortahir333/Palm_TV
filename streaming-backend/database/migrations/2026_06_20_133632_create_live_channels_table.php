<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::create('live_channels', function (Blueprint $table) {
            $table->id();
            $table->string('name'); // Name of the TV Channel (e.g., HBO, Sky Sports, BBC)
            $table->string('slug')->unique(); // URL-friendly name for API routing
            $table->string('category')->nullable(); // News, Sports, Entertainment, Movies
            $table->string('logo_path')->nullable(); // URL or local path to the channel's icon/logo image
            $table->string('stream_url'); // The actual streaming source URL (usually ending in .m3u8)
            $table->text('description')->nullable(); // Optional channel description or current broadcast notes
            $table->boolean('is_active')->default(true); // To quickly toggle the channel online/offline
            $table->boolean('is_featured')->default(false); // To pin it to the top slider in your Flutter application
            $table->timestamps();
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('live_channels');
    }
};