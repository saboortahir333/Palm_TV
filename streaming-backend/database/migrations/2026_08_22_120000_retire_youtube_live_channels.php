<?php

use App\Models\LiveChannel;
use App\Services\CatalogCache;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * YouTube Live embed rows are retired from the public catalog — Play Store
     * policy risk and inconsistent embed playback. HLS-only channels remain.
     */
    public function up(): void
    {
        if (! Schema::hasTable('live_channels')) {
            return;
        }

        LiveChannel::query()
            ->where('source_type', LiveChannel::SOURCE_YOUTUBE)
            ->update([
                'is_active' => false,
                'is_featured' => false,
                'last_status' => LiveChannel::HEALTH_OFFLINE,
            ]);

        CatalogCache::flushLive();
    }

    public function down(): void
    {
        // Intentionally no-op — do not re-enable retired YouTube rows automatically.
    }
};
