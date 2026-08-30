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

        // Wrong / stale international catalog posters from early seed drafts
        'https://image.tmdb.org/t/p/w500/nygVuKZ7gzFgPHmC7tPlou.jpg' =>
            'https://image.tmdb.org/t/p/w500/csDezKNQTZW7Q1gGtsEHkq7qHUj.jpg',
        'https://image.tmdb.org/t/p/w500/tnNlZCSQLGLYLY0fHbV9xX0u9bm.jpg' =>
            'https://image.tmdb.org/t/p/w500/jbAvCACjLf1ZG0unB2tdmx5HAf1.jpg',
        'https://image.tmdb.org/t/p/w500/9cjLn167AF1X9FkMtU5Pgr8Ed01.jpg' =>
            'https://image.tmdb.org/t/p/w500/th4E1yqsE8DGpAseLiUrI60Hf8V.jpg',
        'https://image.tmdb.org/t/p/w500/7vjaCdMw15FE0Kni0NTPghg9zU7.jpg' =>
            'https://static.tvmaze.com/uploads/images/original_untouched/594/1486674.jpg',
        'https://image.tmdb.org/t/p/w500/9PFonBhy6czIxm3RBQ2q2xXDY1p.jpg' =>
            'https://static.tvmaze.com/uploads/images/original_untouched/586/1466410.jpg',
        'https://image.tmdb.org/t/p/w500/reEMJA1kzsc0s1j0fY3CH8eIs8.jpg' =>
            'https://static.tvmaze.com/uploads/images/original_untouched/430/1076004.jpg',
        'https://image.tmdb.org/t/p/w500/34OGjFEbHj0E3lE2J0wFqMdIj2M.jpg' =>
            'https://image.tmdb.org/t/p/w500/mbm8k3GFhXS0ROd9AD1gqYbIFbM.jpg',
        'https://image.tmdb.org/t/p/w500/1S3qfJAM2HB3DXIDGilHNUBaHaQ.jpg' =>
            'https://image.tmdb.org/t/p/w500/riYInlsq2kf1AWoGm80JQW5dLKp.jpg',
        'https://image.tmdb.org/t/p/w500/2EewMXK30ZjX3dz3Z1AX77HM0N4.jpg' =>
            'https://static.tvmaze.com/uploads/images/original_untouched/606/1516540.jpg',
        'https://image.tmdb.org/t/p/w500/odJ4hx6g6vBt4lBWKFD1tI8WSLx.jpg' =>
            'https://image.tmdb.org/t/p/w500/lAXONuqg41NwUMuzMiFvicDET9Y.jpg',
        // Planet Earth II was seeded with a Crown still by mistake
        'https://static.tvmaze.com/uploads/images/original_untouched/480/1201097.jpg' =>
            'https://static.tvmaze.com/uploads/images/original_untouched/87/219457.jpg',
    ];

    /** Google Chromecast sample bucket — only storage.cloud.google.com serves images publicly. */
    private const GOOGLE_SAMPLE_HOST = 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/';

    public static function normalize(?string $path): ?string
    {
        if ($path === null || $path === '') {
            return $path;
        }

        if (isset(self::EXACT_REPLACEMENTS[$path])) {
            return self::EXACT_REPLACEMENTS[$path];
        }

        // Blocked hosts → working Google sample CDN
        $path = str_replace(
            [
                'http://commondatastorage.googleapis.com/gtv-videos-bucket/sample/images/',
                'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/images/',
                'https://storage.googleapis.com/gtv-videos-bucket/sample/images/',
            ],
            self::GOOGLE_SAMPLE_HOST,
            $path
        );

        return $path;
    }
}
