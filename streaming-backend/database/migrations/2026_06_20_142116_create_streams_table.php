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
        Schema::create('streams', function (Blueprint $table) {
            $table->id();
            
            // Link to the primary videos table. Cascades so deleting a video cleans up its streams automatically.
            $table->foreignId('video_id')->constrained()->onDelete('cascade');
            
            $table->string('url'); // The stream or video file location (.m3u8, .mp4, youtube link)
            $table->string('resolution')->default('Auto'); // e.g., 1080p, 720p, 480p, Auto
            
            // Priority ordering for failover handling (e.g., 1 = Primary server, 2 = Backup mirror)
            $table->integer('priority')->default(1); 
            
            $table->timestamps();
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('streams');
    }
};