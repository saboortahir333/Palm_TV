<?php

namespace App\Support;

/**
 * Normalizes poster/thumbnail URLs that are known to fail in clients
 * (dead TMDB paths, blocked Google sample image hosts, etc.).
 */
class ThumbnailUrl
{
    /**
     * Known broken absolute poster URLs → working replacements.
     *
     * @var array<string, string>
     */
    private const EXACT_REPLACEMENTS = [
        // Interstellar — previous TMDB file returns 404
        'https://image.tmdb.org/t/p/w500/gEU2QniE6E77NI6lCU6MvrIdlsR.jpg' =>
            'https://image.tmdb.org/t/p/w500/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg',
        'http://image.tmdb.org/t/p/w500/gEU2QniE6E77NI6lCU6MvrIdlsR.jpg' =>
            'https://image.tmdb.org/t/p/w500/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg',
    ];

    public static function normalize(?string $path): ?string
    {
        if ($path === null || $path === '') {
            return $path;
        }

        if (isset(self::EXACT_REPLACEMENTS[$path])) {
            return self::EXACT_REPLACEMENTS[$path];
        }

        // Google Chromecast sample posters: commondatastorage returns 403;
        // storage.cloud.google.com serves the same files successfully.
        $path = str_replace(
            [
                'http://commondatastorage.googleapis.com/',
                'https://commondatastorage.googleapis.com/',
            ],
            'https://storage.cloud.google.com/',
            $path
        );

        return $path;
    }
}
