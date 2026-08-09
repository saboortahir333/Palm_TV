<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Discovery indexes
        Schema::table('videos', function (Blueprint $table) {
            if (!$this->indexExists('videos', 'videos_is_active_is_featured_index')) {
                $table->index(['is_active', 'is_featured'], 'videos_is_active_is_featured_index');
            }
            if (Schema::hasColumn('videos', 'trending_score')
                && !$this->indexExists('videos', 'videos_is_active_trending_score_index')) {
                $table->index(['is_active', 'trending_score'], 'videos_is_active_trending_score_index');
            }
            if (!$this->indexExists('videos', 'videos_category_id_is_active_index')) {
                $table->index(['category_id', 'is_active'], 'videos_category_id_is_active_index');
            }
        });

        // Favorites uniqueness — dedupe first
        if (Schema::hasTable('favorites') && !$this->indexExists('favorites', 'favorites_user_id_video_id_unique')) {
            $driver = Schema::getConnection()->getDriverName();
            if ($driver === 'mysql') {
                DB::statement('
                    DELETE f1 FROM favorites f1
                    INNER JOIN favorites f2
                    WHERE f1.id > f2.id
                      AND f1.user_id = f2.user_id
                      AND f1.video_id = f2.video_id
                ');
            } else {
                // SQLite / others: delete duplicates keeping min id
                $dupes = DB::table('favorites')
                    ->select('user_id', 'video_id', DB::raw('MIN(id) as keep_id'))
                    ->groupBy('user_id', 'video_id')
                    ->havingRaw('COUNT(*) > 1')
                    ->get();
                foreach ($dupes as $row) {
                    DB::table('favorites')
                        ->where('user_id', $row->user_id)
                        ->where('video_id', $row->video_id)
                        ->where('id', '!=', $row->keep_id)
                        ->delete();
                }
            }

            Schema::table('favorites', function (Blueprint $table) {
                $table->unique(['user_id', 'video_id'], 'favorites_user_id_video_id_unique');
            });
        }

        if (Schema::hasTable('watch_histories')
            && !$this->indexExists('watch_histories', 'watch_histories_user_id_updated_at_index')) {
            Schema::table('watch_histories', function (Blueprint $table) {
                $table->index(['user_id', 'updated_at'], 'watch_histories_user_id_updated_at_index');
            });
        }
    }

    public function down(): void
    {
        Schema::table('videos', function (Blueprint $table) {
            $table->dropIndex('videos_is_active_is_featured_index');
            if (Schema::hasColumn('videos', 'trending_score')) {
                $table->dropIndex('videos_is_active_trending_score_index');
            }
            $table->dropIndex('videos_category_id_is_active_index');
        });

        if (Schema::hasTable('favorites')) {
            Schema::table('favorites', function (Blueprint $table) {
                $table->dropUnique('favorites_user_id_video_id_unique');
            });
        }

        if (Schema::hasTable('watch_histories')) {
            Schema::table('watch_histories', function (Blueprint $table) {
                $table->dropIndex('watch_histories_user_id_updated_at_index');
            });
        }
    }

    private function indexExists(string $table, string $indexName): bool
    {
        $driver = Schema::getConnection()->getDriverName();
        if ($driver === 'sqlite') {
            $rows = DB::select("PRAGMA index_list('{$table}')");
            foreach ($rows as $row) {
                if (($row->name ?? '') === $indexName) {
                    return true;
                }
            }

            return false;
        }

        $db = Schema::getConnection()->getDatabaseName();
        $result = DB::select(
            'SELECT COUNT(*) AS c FROM information_schema.statistics WHERE table_schema = ? AND table_name = ? AND index_name = ?',
            [$db, $table, $indexName]
        );

        return ((int) ($result[0]->c ?? 0)) > 0;
    }
};
