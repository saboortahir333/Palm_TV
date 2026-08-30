<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::table('videos', function (Blueprint $table) {
            if (!Schema::hasColumn('videos', 'content_region')) {
                $table->string('content_region', 8)->nullable()->after('video_type');
            }
            if (!Schema::hasColumn('videos', 'content_language')) {
                $table->string('content_language', 16)->nullable()->after('content_region');
            }
        });

        // Series catalog shells may omit a root stream until episodes are licensed.
        // Avoid doctrine/dbal dependency by altering via SQL when needed.
        $column = collect(DB::select("SHOW COLUMNS FROM videos LIKE 'video_url'"))->first();
        if ($column && strtoupper((string) ($column->Null ?? '')) === 'NO') {
            DB::statement('ALTER TABLE videos MODIFY video_url VARCHAR(2048) NULL');
        }
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('videos', function (Blueprint $table) {
            if (Schema::hasColumn('videos', 'content_language')) {
                $table->dropColumn('content_language');
            }
            if (Schema::hasColumn('videos', 'content_region')) {
                $table->dropColumn('content_region');
            }
        });
    }
};
