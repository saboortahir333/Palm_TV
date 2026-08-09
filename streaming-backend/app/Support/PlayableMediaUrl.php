<?php

namespace App\Support;

/**
 * Rewrites blocked / heavy progressive downloads to smooth adaptive HLS (or light MP4).
 * Huge MKV/MOV files from Blender/FTP stutter even on fast connections.
 */
class PlayableMediaUrl
{
    /** Stable Mux HLS demo — adaptive bitrate, seeks well, low stutter. */
    public const HLS_FEATURE = 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';

    public const HLS_ALT = 'https://test-streams.mux.dev/test_001/stream.m3u8';

    /**
     * Filename → streamable URL.
     *
     * @var array<string, string>
     */
    private const SAMPLE_FILE_MAP = [
        'Sintel.mp4' => self::HLS_FEATURE,
        'BigBuckBunny.mp4' => self::HLS_FEATURE,
        'TearsOfSteel.mp4' => self::HLS_ALT,
        'ElephantsDream.mp4' => self::HLS_ALT,
        'ForBiggerBlazes.mp4' => 'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
        'ForBiggerEscapes.mp4' => 'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
        'ForBiggerFun.mp4' => 'https://samplelib.com/lib/preview/mp4/sample-20s.mp4',
        'ForBiggerJoyrides.mp4' => 'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
        'ForBiggerMeltdowns.mp4' => 'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
        'SubaruOutbackOnStreetAndDirt.mp4' => 'https://samplelib.com/lib/preview/mp4/sample-30s.mp4',
    ];

    public static function normalize(?string $url): ?string
    {
        if ($url === null || $url === '') {
            return $url;
        }

        // Heavy progressive downloads that stutter over the network
        if (
            str_contains($url, 'download.blender.org/')
            || str_contains($url, 'ftp.nluug.nl/')
            || str_contains($url, 'archive.org/download/')
            || str_contains($url, 'Sintel.2010.1080p.mkv')
            || str_contains($url, 'tears_of_steel')
        ) {
            return self::HLS_FEATURE;
        }

        if (str_contains($url, 'gtv-videos-bucket/sample/')) {
            foreach (self::SAMPLE_FILE_MAP as $file => $replacement) {
                if (str_ends_with($url, $file) || str_contains($url, '/'.$file)) {
                    return $replacement;
                }
            }
        }

        if (str_contains($url, 'media.w3.org/2010/05/bunny/trailer.mp4')) {
            return self::HLS_FEATURE;
        }

        // Full W3 bunny MP4 is ~250MB progressive — prefer HLS for smoother play
        if (str_contains($url, 'media.w3.org/2010/05/bunny/movie.mp4')) {
            return self::HLS_FEATURE;
        }

        return $url;
    }
}
