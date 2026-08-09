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
            if (!Schema::hasColumn('live_channels', 'fail_count')) {
                $table->unsignedInteger('fail_count')->default(0)->after('is_premium');
            }
            if (!Schema::hasColumn('live_channels', 'last_status')) {
                $table->string('last_status', 16)->default('healthy')->after('fail_count');
            }
            if (!Schema::hasColumn('live_channels', 'last_checked_at')) {
                $table->timestamp('last_checked_at')->nullable()->after('last_status');
            }
            if (!Schema::hasColumn('live_channels', 'deactivated_by_health')) {
                $table->boolean('deactivated_by_health')->default(false)->after('last_checked_at');
            }
        });

        if (!Schema::hasTable('live_channel_streams')) {
            Schema::create('live_channel_streams', function (Blueprint $table) {
                $table->id();
                $table->foreignId('live_channel_id')->constrained('live_channels')->cascadeOnDelete();
                $table->string('url', 2048);
                $table->string('label', 64)->nullable();
                $table->unsignedInteger('priority')->default(1);
                $table->boolean('is_active')->default(true);
                $table->timestamps();

                $table->index(['live_channel_id', 'is_active', 'priority']);
            });
        }
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('live_channel_streams');

        Schema::table('live_channels', function (Blueprint $table) {
            foreach (['fail_count', 'last_status', 'last_checked_at', 'deactivated_by_health'] as $column) {
                if (Schema::hasColumn('live_channels', $column)) {
                    $table->dropColumn($column);
                }
            }
        });
    }
};
