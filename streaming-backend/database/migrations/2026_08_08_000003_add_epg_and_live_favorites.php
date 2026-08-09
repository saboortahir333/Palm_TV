<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Phase 4: manual EPG programs + unique live-channel favorites.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('epg_programs')) {
            Schema::create('epg_programs', function (Blueprint $table) {
                $table->id();
                $table->foreignId('live_channel_id')
                    ->constrained('live_channels')
                    ->cascadeOnDelete();
                $table->string('title');
                $table->text('description')->nullable();
                $table->timestamp('start_at');
                $table->timestamp('end_at');
                $table->timestamps();

                $table->index(['live_channel_id', 'start_at', 'end_at'], 'epg_channel_window_index');
            });
        }

        if (Schema::hasTable('favorites')
            && ! $this->indexExists('favorites', 'favorites_user_id_live_channel_id_unique')
        ) {
            $driver = Schema::getConnection()->getDriverName();
            if ($driver === 'mysql') {
                DB::statement('
                    DELETE f1 FROM favorites f1
                    INNER JOIN favorites f2
                    WHERE f1.id > f2.id
                      AND f1.user_id = f2.user_id
                      AND f1.live_channel_id IS NOT NULL
                      AND f1.live_channel_id = f2.live_channel_id
                ');
            }

            Schema::table('favorites', function (Blueprint $table) {
                $table->unique(
                    ['user_id', 'live_channel_id'],
                    'favorites_user_id_live_channel_id_unique'
                );
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('epg_programs');

        if (Schema::hasTable('favorites')
            && $this->indexExists('favorites', 'favorites_user_id_live_channel_id_unique')
        ) {
            Schema::table('favorites', function (Blueprint $table) {
                $table->dropUnique('favorites_user_id_live_channel_id_unique');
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
