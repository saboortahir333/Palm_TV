<?php

namespace App\Services\Gateway;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Log;

/**
 * Redis/database cache-aside helper that records HIT/MISS for the API gateway.
 */
class CacheAside
{
    /**
     * @template T
     * @param  callable(): T  $callback
     * @return T
     */
    public static function remember(string $key, int $ttlSeconds, callable $callback): mixed
    {
        try {
            if (Cache::has($key)) {
                self::mark('HIT');

                return Cache::get($key);
            }

            $value = $callback();
            Cache::put($key, $value, $ttlSeconds);
            self::mark('MISS');

            return $value;
        } catch (\Throwable $e) {
            Log::warning('CacheAside failed; building live', [
                'key' => $key,
                'error' => $e->getMessage(),
            ]);
            self::mark('BYPASS');

            return $callback();
        }
    }

    public static function mark(string $status): void
    {
        if (! app()->bound('request')) {
            return;
        }

        $request = request();
        if ($request === null) {
            return;
        }

        // Prefer HIT if any prior remember on this request already hit.
        $existing = $request->attributes->get('gateway_cache');
        if ($existing === 'HIT' && $status === 'MISS') {
            return;
        }

        $request->attributes->set('gateway_cache', $status);
    }
}
