<?php

namespace App\Providers;

use App\Models\Banner;
use App\Models\Category;
use App\Services\CatalogCache;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        $bust = function () {
            CatalogCache::flushCatalog();
            Cache::forget(CatalogCache::BANNERS_KEY);
        };

        Banner::saved($bust);
        Banner::deleted($bust);
        Category::saved($bust);
        Category::deleted($bust);
    }
}
