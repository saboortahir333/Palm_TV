<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('watch_histories')) {
            return;
        }

        Schema::table('watch_histories', function (Blueprint $table) {
            if (!Schema::hasColumn('watch_histories', 'episode_id')) {
                // 0 = movie / non-episode row. Real episode ids are > 0.
                $table->unsignedBigInteger('episode_id')->default(0)->after('video_id');
                $table->index('episode_id');
            }
        });

        // Replace (user_id, video_id) unique so one series can keep many episode rows.
        try {
            Schema::table('watch_histories', function (Blueprint $table) {
                $table->dropUnique(['user_id', 'video_id']);
            });
        } catch (\Throwable) {
            // Index name may differ on some hosts.
            try {
                Schema::table('watch_histories', function (Blueprint $table) {
                    $table->dropUnique('watch_histories_user_id_video_id_unique');
                });
            } catch (\Throwable) {
                //
            }
        }

        try {
            Schema::table('watch_histories', function (Blueprint $table) {
                $table->unique(['user_id', 'video_id', 'episode_id'], 'watch_histories_user_video_episode_unique');
            });
        } catch (\Throwable) {
            // already exists
        }
    }

    public function down(): void
    {
        if (!Schema::hasTable('watch_histories')) {
            return;
        }

        try {
            Schema::table('watch_histories', function (Blueprint $table) {
                $table->dropUnique('watch_histories_user_video_episode_unique');
            });
        } catch (\Throwable) {
            //
        }

        try {
            Schema::table('watch_histories', function (Blueprint $table) {
                $table->unique(['user_id', 'video_id']);
            });
        } catch (\Throwable) {
            //
        }

        if (Schema::hasColumn('watch_histories', 'episode_id')) {
            Schema::table('watch_histories', function (Blueprint $table) {
                $table->dropColumn('episode_id');
            });
        }
    }
};
