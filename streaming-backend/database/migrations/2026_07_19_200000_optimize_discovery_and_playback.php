<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Netflix-style control-plane optimizations ($0):
 * - play_count / trending_score for discovery
 * - FULLTEXT search (MySQL)
 * - unique watch history per user+video
 * - playback_events event bus table (Kafka substitute)
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('videos', function (Blueprint $table) {
            if (!Schema::hasColumn('videos', 'play_count')) {
                $table->unsignedBigInteger('play_count')->default(0)->after('is_active');
            }
            if (!Schema::hasColumn('videos', 'trending_score')) {
                $table->unsignedInteger('trending_score')->default(0)->after('play_count');
            }
        });

        // Deduplicate watch history before unique index (keep newest row per pair)
        if (Schema::hasTable('watch_histories')) {
            $driver = Schema::getConnection()->getDriverName();
            if ($driver === 'mysql') {
                DB::statement('
                    DELETE wh1 FROM watch_histories wh1
                    INNER JOIN watch_histories wh2
                      ON wh1.user_id = wh2.user_id
                     AND wh1.video_id = wh2.video_id
                     AND wh1.id < wh2.id
                ');
            } else {
                // SQLite / others
                DB::statement('
                    DELETE FROM watch_histories
                    WHERE id NOT IN (
                        SELECT MAX(id) FROM watch_histories GROUP BY user_id, video_id
                    )
                ');
            }

            try {
                Schema::table('watch_histories', function (Blueprint $table) {
                    $table->unique(['user_id', 'video_id']);
                });
            } catch (\Throwable) {
                // unique index may already exist on prod
            }
        }

        Schema::create('playback_events', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->nullable()->constrained()->nullOnDelete();
            $table->foreignId('video_id')->nullable()->constrained()->nullOnDelete();
            $table->string('event_type', 64); // play_start, play_progress, play_complete, play_error, search_query
            $table->unsignedInteger('position_seconds')->nullable();
            $table->string('error_code', 64)->nullable();
            $table->json('meta')->nullable();
            $table->timestamps();

            $table->index(['event_type', 'created_at']);
            $table->index(['video_id', 'created_at']);
        });

        if (Schema::getConnection()->getDriverName() === 'mysql') {
            // Ignore if already present (re-run safety)
            try {
                DB::statement('ALTER TABLE videos ADD FULLTEXT INDEX videos_title_description_fulltext (title, description)');
            } catch (\Throwable) {
                // index may already exist
            }
        }
    }

    public function down(): void
    {
        if (Schema::getConnection()->getDriverName() === 'mysql') {
            try {
                DB::statement('ALTER TABLE videos DROP INDEX videos_title_description_fulltext');
            } catch (\Throwable) {
                //
            }
        }

        Schema::dropIfExists('playback_events');

        Schema::table('watch_histories', function (Blueprint $table) {
            $table->dropUnique(['user_id', 'video_id']);
        });

        Schema::table('videos', function (Blueprint $table) {
            if (Schema::hasColumn('videos', 'trending_score')) {
                $table->dropColumn('trending_score');
            }
            if (Schema::hasColumn('videos', 'play_count')) {
                $table->dropColumn('play_count');
            }
        });
    }
};
