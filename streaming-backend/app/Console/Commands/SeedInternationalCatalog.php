<?php

namespace App\Console\Commands;

use Database\Seeders\InternationalCatalogSeeder;
use Illuminate\Console\Command;

/**
 * One-shot production fix: populate international movies/series in the DB.
 * Run on cPanel after uploading InternationalCatalogSeeder.php.
 */
class SeedInternationalCatalog extends Command
{
    protected $signature = 'catalog:seed-international';

    protected $description = 'Seed international movies & series (Hollywood/global catalog)';

    public function handle(): int
    {
        $this->info('Seeding international catalog (movies, series, episodes)...');

        $before = \App\Models\Video::where('is_active', true)->count();

        $this->call('db:seed', [
            '--class' => InternationalCatalogSeeder::class,
            '--force' => true,
        ]);

        $this->call('db:seed', [
            '--class' => \Database\Seeders\FixBrokenThumbnailsSeeder::class,
            '--force' => true,
        ]);

        $after = \App\Models\Video::where('is_active', true)->count();
        $intl = \App\Models\Video::query()
            ->where('is_active', true)
            ->where(function ($q) {
                $q->whereNull('content_region')
                    ->orWhere('content_region', '!=', 'IN');
            })
            ->count();
        $indian = \App\Models\Video::query()
            ->where('is_active', true)
            ->where('content_region', 'IN')
            ->count();

        $this->newLine();
        $this->info("Active videos: {$after} (was {$before})");
        $this->info("International (non-IN): {$intl}");
        $this->info("Indian TV (IN): {$indian}");
        $this->info('Catalog cache flushed. Refresh Filament Videos list.');

        return self::SUCCESS;
    }
}
