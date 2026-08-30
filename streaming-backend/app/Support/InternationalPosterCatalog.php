<?php

namespace App\Support;

/**
 * Verified poster URLs for the international VOD catalog.
 * Movie art from TMDB (HTTP 200 on image.tmdb.org); series/docs from TVMaze.
 */
class InternationalPosterCatalog
{
    private const TMDB = 'https://image.tmdb.org/t/p/w500';

    /** @var array<string, string> title => absolute poster URL */
    private const POSTERS = [
        // ── Featured movies (TMDB) ───────────────────────────────────────
        'Inception' => self::TMDB.'/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg',
        'Interstellar' => self::TMDB.'/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg',
        'The Dark Knight' => self::TMDB.'/qJ2tW6WMUDux911r6m7haRef0WH.jpg',
        'The Last House on the Left' => self::TMDB.'/2Y35XCUS8U8vC8vs0HDEVkPu1BM.jpg',
        'The Irishman' => self::TMDB.'/mbm8k3GFhXS0ROd9AD1gqYbIFbM.jpg',
        'Enola Holmes' => self::TMDB.'/riYInlsq2kf1AWoGm80JQW5dLKp.jpg',
        'Army of the Dead' => self::TMDB.'/jbAvCACjLf1ZG0unB2tdmx5HAf1.jpg',

        // ── Trending movies (TMDB) ───────────────────────────────────────
        'Extraction' => self::TMDB.'/csDezKNQTZW7Q1gGtsEHkq7qHUj.jpg',
        'Red Notice' => self::TMDB.'/lAXONuqg41NwUMuzMiFvicDET9Y.jpg',
        'Don\'t Look Up' => self::TMDB.'/th4E1yqsE8DGpAseLiUrI60Hf8V.jpg',
        'Glass Onion: A Knives Out Mystery' => self::TMDB.'/vDGr1YdrlfbU9wxTOdpf3zChmv9.jpg',
        'The Gray Man' => self::TMDB.'/8cXbitsS6dWQ5gfMTZdorpAAzEH.jpg',
        'Sintel' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/Sintel.jpg',
        'Big Buck Bunny' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/BigBuckBunny.jpg',

        // ── Trending series (TVMaze) ─────────────────────────────────────
        'Breaking Bad' => 'https://static.tvmaze.com/uploads/images/original_untouched/501/1253519.jpg',
        'Stranger Things' => 'https://static.tvmaze.com/uploads/images/original_untouched/595/1489169.jpg',
        'The Boys' => 'https://static.tvmaze.com/uploads/images/original_untouched/619/1547768.jpg',
        'Wednesday' => 'https://static.tvmaze.com/uploads/images/original_untouched/586/1466410.jpg',
        'Squid Game' => 'https://static.tvmaze.com/uploads/images/original_untouched/576/1440521.jpg',
        'Money Heist' => 'https://static.tvmaze.com/uploads/images/original_untouched/430/1076004.jpg',
        'Ozark' => 'https://static.tvmaze.com/uploads/images/original_untouched/398/996611.jpg',
        'The Witcher' => 'https://static.tvmaze.com/uploads/images/original_untouched/594/1486674.jpg',
        'The Crown' => 'https://static.tvmaze.com/uploads/images/original_untouched/632/1580063.jpg',
        'Black Mirror' => 'https://static.tvmaze.com/uploads/images/original_untouched/564/1411764.jpg',
        'Narcos' => 'https://static.tvmaze.com/uploads/images/original_untouched/498/1246087.jpg',
        'You' => 'https://static.tvmaze.com/uploads/images/original_untouched/564/1412472.jpg',
        'Lucifer' => 'https://static.tvmaze.com/uploads/images/original_untouched/346/865655.jpg',
        'Dark' => 'https://static.tvmaze.com/uploads/images/original_untouched/504/1262352.jpg',
        'Peaky Blinders' => 'https://static.tvmaze.com/uploads/images/original_untouched/48/122213.jpg',

        // ── Documentaries (TVMaze) ───────────────────────────────────────
        'Planet Earth II' => 'https://static.tvmaze.com/uploads/images/original_untouched/87/219457.jpg',
        'Our Planet' => 'https://static.tvmaze.com/uploads/images/original_untouched/606/1516540.jpg',
        'Cosmos: A Spacetime Odyssey' => 'https://static.tvmaze.com/uploads/images/original_untouched/402/1006408.jpg',
    ];

    /**
     * Episode stills (TVMaze medium landscape) — verified paths.
     *
     * @var array<string, array<string, string>> series => "S{season}E{ep}" => url
     */
    private const EPISODE_STILLS = [
        'Breaking Bad' => [
            'S1E1' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012681.jpg',
            'S1E2' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012682.jpg',
            'S1E3' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012683.jpg',
            'S1E4' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012684.jpg',
        ],
        'Stranger Things' => [
            'S1E1' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855786.jpg',
            'S1E2' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855787.jpg',
            'S1E3' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855788.jpg',
            'S1E4' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855789.jpg',
        ],
        'The Boys' => [
            'S1E1' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515724.jpg',
            'S1E2' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515781.jpg',
            'S1E3' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515785.jpg',
            'S1E4' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515787.jpg',
        ],
    ];

    public static function posterForTitle(string $title): ?string
    {
        return self::POSTERS[$title] ?? null;
    }

    public static function episodeStill(string $seriesTitle, int $season, int $episode): ?string
    {
        $key = 'S'.$season.'E'.$episode;

        return self::EPISODE_STILLS[$seriesTitle][$key]
            ?? self::posterForTitle($seriesTitle);
    }

    /** @return array<string, string> */
    public static function allPosters(): array
    {
        return self::POSTERS;
    }
}
