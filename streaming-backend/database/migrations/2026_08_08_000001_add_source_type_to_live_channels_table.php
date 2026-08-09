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
        Schema::table('live_channels', function (Blueprint $table) {
            if (!Schema::hasColumn('live_channels', 'source_type')) {
                $table->string('source_type', 16)->default('hls')->after('slug');
            }

            if (!Schema::hasColumn('live_channels', 'youtube_video_id')) {
                $table->string('youtube_video_id', 64)->nullable()->after('stream_url');
            }

            if (!Schema::hasColumn('live_channels', 'youtube_channel_id')) {
                $table->string('youtube_channel_id', 64)->nullable()->after('youtube_video_id');
            }
        });

        // YouTube-sourced channels are played through the official embed and
        // therefore have no .m3u8 of their own.
        Schema::table('live_channels', function (Blueprint $table) {
            $table->string('stream_url', 2048)->nullable()->change();
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('live_channels', function (Blueprint $table) {
            foreach (['source_type', 'youtube_video_id', 'youtube_channel_id'] as $column) {
                if (Schema::hasColumn('live_channels', $column)) {
                    $table->dropColumn($column);
                }
            }
        });
    }
};
