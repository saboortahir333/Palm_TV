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
        Schema::create('videos', function (Blueprint $table) {
            $table->id();
            
            // Establishes the relationship linking this video asset to its parent category row
            $table->foreignId('category_id')
                ->nullable()
                ->constrained()
                ->onDelete('set null'); // Keeps the video safe even if its category row is deleted

            $table->string('title');
            $table->text('description')->nullable();
            $table->string('thumbnail_path')->nullable(); // For video poster artwork or thumbnail
            $table->string('video_type')->default('vod'); // 'vod' (Video-on-Demand) or 'live' (Live Stream)
            $table->string('video_url'); // Can be a local storage path or an external HLS (.m3u8)/MP4 stream URL
            $table->integer('duration')->nullable(); // Duration in seconds (null for live streams)
            
            $table->boolean('is_featured')->default(false);
            $table->boolean('is_active')->default(true);
            $table->timestamps();
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('videos');
    }
};