<?php

namespace App\Console\Commands;

use Database\Seeders\FixBrokenThumbnailsSeeder;
use Illuminate\Console\Command;

/**
 * Repair poster/thumbnail URLs in the DB without re-seeding full catalog.
 */
class FixCatalogPosters extends Command
{
    protected $signature = 'catalog:fix-posters';

    protected $description = 'Fix broken video and episode poster URLs (TMDB/TVMaze/YouTube)';

    public function handle(): int
    {
        $this->info('Repairing catalog posters...');

        $this->call('db:seed', [
            '--class' => FixBrokenThumbnailsSeeder::class,
            '--force' => true,
        ]);

        $this->info('Done. Refresh Filament or the mobile home screen.');

        return self::SUCCESS;
    }
}
