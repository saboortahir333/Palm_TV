<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Registry of what each account has downloaded. The media bytes stay on the
     * device; this table is what lets the library survive a reinstall and
     * follow the user onto a second device.
     */
    public function up(): void
    {
        if (Schema::hasTable('user_downloads')) {
            return;
        }

        Schema::create('user_downloads', function (Blueprint $table) {
            // Hosts that default to MyISAM parse the foreign keys below and
            // then silently discard them, which would leak orphan rows.
            $table->engine = 'InnoDB';

            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('video_id')->constrained()->cascadeOnDelete();
            $table->timestamps();

            $table->unique(['user_id', 'video_id'], 'user_downloads_user_video_unique');
            $table->index(['user_id', 'updated_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('user_downloads');
    }
};
