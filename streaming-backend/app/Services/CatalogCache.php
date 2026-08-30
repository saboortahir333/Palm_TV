<?php

namespace App\Services;

use Illuminate\Support\Facades\Cache;

/**
 * Zero-cost EVCache substitute: Laravel cache (database/file/redis).
 * Catalog payloads are shared; personalized rows are never stored here.
 */
class CatalogCache
{
    public const HOME_GUEST_KEY = 'palm:catalog:home:guest';
    public const BANNERS_KEY = 'palm:catalog:banners';
    public const TRENDING_KEY = 'palm:catalog:trending';
    public const LIVE_HOME_KEY = 'palm:catalog:live:home';
    public const LIVE_CHANNELS_KEY = 'palm:catalog:live:channels';
    public const LIVE_HOME_ROW_KEY = 'palm:catalog:live:home:row';
    public const ADS_CONFIG_KEY = 'palm:catalog:ads-config';

    public const HOME_TTL_SECONDS = 180;      // 3 min
    public const BANNERS_TTL_SECONDS = 300;   // 5 min
    public const VIDEO_TTL_SECONDS = 600;     // 10 min
    public const TRENDING_TTL_SECONDS = 900;  // 15 min
    public const SEARCH_TTL_SECONDS = 120;
    public const LIVE_TTL_SECONDS = 120;      // Live line-ups change more often
    public const RELATED_TTL_SECONDS = 300;   // 5 min
    public const ADS_TTL_SECONDS = 3600;      // 1 hour
    public const EPG_TTL_SECONDS = 120;

    public static function videoKey(int|string $id): string
    {
        return "palm:catalog:video:{$id}";
    }

    public static function relatedKey(int|string $id): string
    {
        return "palm:catalog:video:{$id}:related";
    }

    public static function searchKey(string $query): string
    {
        return 'palm:catalog:search:'.md5(mb_strtolower(trim($query)));
    }

    public static function categoryKey(string $slug): string
    {
        return 'palm:catalog:category:'.md5(mb_strtolower(trim($slug)));
    }

    public static function liveChannelKey(string $slug): string
    {
        return 'palm:catalog:live:channel:'.md5(mb_strtolower(trim($slug)));
    }

    public static function epgKey(string $slug, string $date): string
    {
        return 'palm:catalog:live:epg:'.md5(mb_strtolower(trim($slug))).':'.$date;
    }

    /** Bust all shared catalog caches after admin edits. */
    public static function flushCatalog(): void
    {
        Cache::forget(self::HOME_GUEST_KEY);
        Cache::forget(self::BANNERS_KEY);
        Cache::forget(self::TRENDING_KEY);
    }

    /** Bust the shared live line-up caches. */
    public static function flushLive(): void
    {
        Cache::forget(self::LIVE_HOME_KEY);
        Cache::forget(self::LIVE_CHANNELS_KEY);
        Cache::forget(self::LIVE_HOME_ROW_KEY);
    }

    public static function forgetLiveChannel(?string $slug): void
    {
        if (blank($slug)) {
            return;
        }

        Cache::forget(self::liveChannelKey($slug));
    }

    /**
     * Bust a single video detail cache only.
     * Do NOT flush the shared home catalog on every play — that thrashes Redis/DB
     * under load. Home/trending refresh via TTL + palm:recompute-trending.
     */
    public static function forgetVideo(int|string $id): void
    {
        Cache::forget(self::videoKey($id));
        Cache::forget(self::relatedKey($id));
    }

    /** Admin / catalog edits that change discovery rows. */
    public static function forgetVideoAndCatalog(int|string $id): void
    {
        self::forgetVideo($id);
        self::flushCatalog();
    }

    public static function forgetAdsConfig(): void
    {
        Cache::forget(self::ADS_CONFIG_KEY);
    }
}
