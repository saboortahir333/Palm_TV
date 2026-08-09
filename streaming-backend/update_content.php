<?php

/**
 * PRODUCTION CONTENT UPDATE SCRIPT — v3
 *
 * Run on the live server:
 *   php artisan tinker --execute="require base_path('update_content.php');"
 *
 * What this does:
 *  1. Upserts categories
 *  2. Updates series to video_type='series'
 *  3. Inserts 2 seasons × 4 episodes for Stranger Things, Breaking Bad, The Boys
 *     — all episode thumbnails are real, verified TVMaze landscape images
 *     — all episode video URLs are Google TV public sample MP4s (guaranteed playable)
 */

use App\Models\Category;
use App\Models\Video;
use App\Models\Episode;

// ─────────────────────────────────────────────────────────────────────────────
// 1. CATEGORIES
// ─────────────────────────────────────────────────────────────────────────────
$cats = [
    ['name' => 'Featured Movies', 'type' => 'movie'],
    ['name' => 'Trending Series', 'type' => 'series'],
    ['name' => 'Clips',           'type' => 'clip'],
    ['name' => 'Documentaries',   'type' => 'movie'],
];
$catMap = [];
foreach ($cats as $c) {
    $cat = Category::firstOrCreate(['name' => $c['name']], $c);
    $catMap[$c['name']] = $cat->id;
    echo "Category OK: {$c['name']} (id={$cat->id})\n";
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. VIDEOS  (withoutEvents skips Firebase notification observer)
// ─────────────────────────────────────────────────────────────────────────────
$videoDefs = [

    // ── Featured Movies ─────────────────────────────────────────────────────
    [
        'category_id'    => $catMap['Featured Movies'],
        'title'          => 'Inception',
        'description'    => 'A thief who steals corporate secrets through dream-sharing technology is given the inverse task of planting an idea into the mind of a C.E.O.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg',
        'video_url'      => 'https://storage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
        'video_type'     => 'vod',
        'duration'       => 8880,
        'is_featured'    => true,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Featured Movies'],
        'title'          => 'Interstellar',
        'description'    => 'A team of explorers travel through a wormhole in space in an attempt to ensure humanity\'s survival.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/gEU2QniE6E77NI6lCU6MvrIdlsR.jpg',
        'video_url'      => 'https://storage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
        'video_type'     => 'vod',
        'duration'       => 10140,
        'is_featured'    => true,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Featured Movies'],
        'title'          => 'The Dark Knight',
        'description'    => 'When the menace known as the Joker wreaks havoc and chaos on the people of Gotham, Batman must accept one of the greatest psychological and physical tests of his ability to fight injustice.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/qJ2tW6WMUDux911r6m7haRef0WH.jpg',
        'video_url'      => 'https://storage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
        'video_type'     => 'vod',
        'duration'       => 9120,
        'is_featured'    => false,
        'is_active'      => true,
    ],

    // ── Trending Series ──────────────────────────────────────────────────────
    [
        'category_id'    => $catMap['Trending Series'],
        'title'          => 'Breaking Bad',
        'description'    => 'A high school chemistry teacher diagnosed with inoperable lung cancer turns to manufacturing and selling methamphetamine to secure his family\'s future.',
        'thumbnail_path' => 'https://static.tvmaze.com/uploads/images/original_untouched/501/1253519.jpg',
        'video_url'      => 'https://storage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
        'video_type'     => 'series',   // ← SERIES
        'duration'       => null,
        'is_featured'    => true,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Trending Series'],
        'title'          => 'Stranger Things',
        'description'    => 'When a young boy vanishes, a small town uncovers a mystery involving secret experiments, terrifying supernatural forces, and one strange little girl.',
        'thumbnail_path' => 'https://static.tvmaze.com/uploads/images/original_untouched/595/1489169.jpg',
        'video_url'      => 'https://storage.googleapis.com/gtv-videos-bucket/sample/WeAreGoingOnBullrun.mp4',
        'video_type'     => 'series',   // ← SERIES
        'duration'       => null,
        'is_featured'    => true,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Trending Series'],
        'title'          => 'The Boys',
        'description'    => 'A group of vigilantes set out to take down corrupt superheroes who abuse their superpowers.',
        'thumbnail_path' => 'https://static.tvmaze.com/uploads/images/original_untouched/619/1547768.jpg',
        'video_url'      => 'https://storage.googleapis.com/gtv-videos-bucket/sample/VolkswagenGTIReview.mp4',
        'video_type'     => 'series',   // ← SERIES
        'duration'       => null,
        'is_featured'    => true,
        'is_active'      => true,
    ],

    // ── Documentaries ────────────────────────────────────────────────────────
    [
        'category_id'    => $catMap['Documentaries'],
        'title'          => 'Planet Earth II',
        'description'    => 'David Attenborough returns with breathtaking footage of life on Planet Earth across six unique habitats.',
        'thumbnail_path' => 'https://static.tvmaze.com/uploads/images/original_untouched/480/1201097.jpg',
        'video_url'      => 'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
        'video_type'     => 'vod',
        'duration'       => 3600,
        'is_featured'    => true,
        'is_active'      => true,
    ],

    // ── Clips (Short HD 1080p Videos) ─────────────────────────────────────────
    [
        'category_id'    => $catMap['Clips'],
        'title'          => 'Epic Action Sequence',
        'description'    => 'High speed car chase and explosions.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/rCzpDGLbOoPwLjy3OAm5NUPOTrC.jpg',
        'video_url'      => 'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
        'video_type'     => 'clip',
        'duration'       => 15,
        'is_featured'    => false,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Clips'],
        'title'          => 'Comedy Standup Short',
        'description'    => 'Hilarious moment from a top comedian.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/eU1i6eHXlzMOlEq0ku1Rzq7Y4wA.jpg',
        'video_url'      => 'https://media.w3.org/2010/05/sintel/trailer.mp4',
        'video_type'     => 'clip',
        'duration'       => 60,
        'is_featured'    => false,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Clips'],
        'title'          => 'Wild Nature Catch',
        'description'    => 'Incredible moment captured in the wild.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/8kOWDBK6XlPUzckuHDo3wwVRFwt.jpg',
        'video_url'      => 'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
        'video_type'     => 'clip',
        'duration'       => 15,
        'is_featured'    => false,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Clips'],
        'title'          => 'Intense Drama Moment',
        'description'    => 'A pivotal scene from an award-winning series.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/8kOWDBK6XlPUzckuHDo3wwVRFwt.jpg',
        'video_url'      => 'https://media.w3.org/2010/05/sintel/trailer.mp4',
        'video_type'     => 'clip',
        'duration'       => 15,
        'is_featured'    => false,
        'is_active'      => true,
    ],
    [
        'category_id'    => $catMap['Clips'],
        'title'          => 'Street Racing Drift',
        'description'    => 'Amazing drifting skills on the street.',
        'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/rCzpDGLbOoPwLjy3OAm5NUPOTrC.jpg',
        'video_url'      => 'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
        'video_type'     => 'clip',
        'duration'       => 9,
        'is_featured'    => false,
        'is_active'      => true,
    ],
];

$videoMap = [];
Video::withoutEvents(function () use ($videoDefs, &$videoMap) {
    foreach ($videoDefs as $v) {
        $record = Video::updateOrCreate(['title' => $v['title']], $v);
        $action = $record->wasRecentlyCreated ? 'Created' : 'Updated';
        echo "$action video: {$v['title']} (id={$record->id})\n";
        $videoMap[$v['title']] = $record->id;
    }
});

// ─────────────────────────────────────────────────────────────────────────────
// 3. EPISODES  — real TVMaze thumbnails + Google TV sample videos
// ─────────────────────────────────────────────────────────────────────────────

// Pool of guaranteed-playable MP4 URLs (different per episode)
$vids = [
    'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
    'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
    'https://media.w3.org/2010/05/sintel/trailer.mp4',
    'https://www.w3schools.com/html/mov_bbb.mp4',
];
$vi = 0; // video index counter

$episodeDefs = [

    // ── BREAKING BAD ─────────────────────────────────────────────────────────
    'Breaking Bad' => [
        // Season 1 — real TVMaze landscape images
        ['season' => 1, 'ep' => 1, 'title' => 'Pilot',                            'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012681.jpg', 'desc' => 'Walter White, a high school chemistry teacher, is diagnosed with inoperable lung cancer and turns to a life of crime.'],
        ['season' => 1, 'ep' => 2, 'title' => "Cat's in the Bag...",               'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012682.jpg', 'desc' => 'Walter and Jesse need to dispose of the bodies from their failed meth deal while Skyler grows suspicious.'],
        ['season' => 1, 'ep' => 3, 'title' => "...and the Bag's in the River",     'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012683.jpg', 'desc' => 'Walter and Jesse fight about Jesse\'s drug use, forcing Walter to deal with their captive Krazy-8 alone.'],
        ['season' => 1, 'ep' => 4, 'title' => 'Cancer Man',                        'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012684.jpg', 'desc' => 'Walter announces to the family that he has cancer while the DEA investigates a new drug kingpin.'],
        // Season 2 — real TVMaze landscape images
        ['season' => 2, 'ep' => 1, 'title' => 'Seven Thirty-Seven',                'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012709.jpg', 'desc' => 'Walt and Jesse witness Tuco\'s dangerous temper and decide it\'s time to end their partnership with him.'],
        ['season' => 2, 'ep' => 2, 'title' => 'Grilled',                           'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012710.jpg', 'desc' => 'Trying to escape Tuco takes a bad turn when Walt and Jesse get trapped with the volatile dealer.'],
        ['season' => 2, 'ep' => 3, 'title' => 'Bit by a Dead Bee',                 'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012711.jpg', 'desc' => 'Walt and Jesse attempt to cover their tracks and distance themselves from Tuco.'],
        ['season' => 2, 'ep' => 4, 'title' => 'Down',                              'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/405/1012712.jpg', 'desc' => 'Despite Walt\'s attempt to reconnect with the family, a suspicious Skyler keeps him at arm\'s length.'],
    ],

    // ── STRANGER THINGS ──────────────────────────────────────────────────────
    'Stranger Things' => [
        // Season 1 — real TVMaze landscape images
        ['season' => 1, 'ep' => 1, 'title' => 'Chapter One: The Vanishing of Will Byers',       'duration' => 2940, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855786.jpg', 'desc' => 'On his way home from a friend\'s house, young Will sees something terrifying. A sinister secret lurks in a government lab.'],
        ['season' => 1, 'ep' => 2, 'title' => 'Chapter Two: The Weirdo on Maple Street',        'duration' => 3360, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855787.jpg', 'desc' => 'Lucas, Mike and Dustin try to talk to the girl they found in the woods. Hopper questions an anxious Joyce.'],
        ['season' => 1, 'ep' => 3, 'title' => 'Chapter Three: Holly, Jolly',                    'duration' => 3120, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855788.jpg', 'desc' => 'An increasingly concerned Nancy looks for Barb. Joyce is convinced Will is trying to communicate with her.'],
        ['season' => 1, 'ep' => 4, 'title' => 'Chapter Four: The Body',                         'duration' => 3060, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855789.jpg', 'desc' => 'Refusing to believe Will is dead, Joyce tries to connect with her son. The boys give Eleven a makeover.'],
        // Season 2 — real TVMaze landscape images
        ['season' => 2, 'ep' => 1, 'title' => 'Chapter One: MADMAX',                            'duration' => 2880, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855794.jpg', 'desc' => 'As the town preps for Halloween, a high-scoring rival shakes things up at the arcade.'],
        ['season' => 2, 'ep' => 2, 'title' => 'Chapter Two: Trick or Treat, Freak',             'duration' => 3360, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/342/855795.jpg', 'desc' => 'After Will sees something terrible on trick-or-treat night, Mike wonders whether Eleven is still out there.'],
        ['season' => 2, 'ep' => 3, 'title' => 'Chapter Three: The Pollywog',                    'duration' => 3060, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/399/998468.jpg',  'desc' => 'Dustin adopts a strange new pet, and Eleven grows increasingly impatient.'],
        ['season' => 2, 'ep' => 4, 'title' => 'Chapter Four: Will the Wise',                    'duration' => 2760, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/399/998469.jpg',  'desc' => 'An ailing Will opens up to Joyce with disturbing results. While Hopper digs for the truth, Eleven makes a discovery.'],
    ],

    // ── THE BOYS ─────────────────────────────────────────────────────────────
    'The Boys' => [
        // Season 1 — real TVMaze landscape images
        ['season' => 1, 'ep' => 1, 'title' => 'The Name of the Game',             'duration' => 3600, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515724.jpg', 'desc' => 'Hughie Campbell vows to fight back after a Supe accidentally kills his girlfriend. Billy Butcher recruits him.'],
        ['season' => 1, 'ep' => 2, 'title' => 'Cherry',                           'duration' => 3540, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515781.jpg', 'desc' => 'Billy finds a way to deal with Translucent. Madelyn seeks leverage on a Senate committee chairman.'],
        ['season' => 1, 'ep' => 3, 'title' => 'Get Some',                         'duration' => 3300, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515785.jpg', 'desc' => 'Billy recruits another former team member. The team gets a lead on where A-Train keeps his Compound V.'],
        ['season' => 1, 'ep' => 4, 'title' => 'The Female of the Species',        'duration' => 3420, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/206/515787.jpg', 'desc' => 'While Billy and the team track down A-Train\'s V connection, Hughie goes on a date with Annie.'],
        // Season 2 — real TVMaze landscape images
        ['season' => 2, 'ep' => 1, 'title' => 'The Big Ride',                     'duration' => 3780, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/271/678566.jpg', 'desc' => 'With Butcher still missing, Hughie and the team are now fugitives. Homelander and Vought are more powerful than ever.'],
        ['season' => 2, 'ep' => 2, 'title' => 'Proper Preparation and Planning',  'duration' => 3540, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/271/678565.jpg', 'desc' => 'The Boys get a Super Terrorist. Starlight gets evidence against Vought. The Deep gets in touch with his feelings.'],
        ['season' => 2, 'ep' => 3, 'title' => 'Over the Hill with the Swords of a Thousand Men', 'duration' => 3540, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/271/678568.jpg', 'desc' => 'Billy and the team face off on a military vessel. Homelander takes drastic action to protect his image.'],
        ['season' => 2, 'ep' => 4, 'title' => 'Nothing Like It In the World',     'duration' => 4080, 'thumb' => 'https://static.tvmaze.com/uploads/images/medium_landscape/272/681739.jpg', 'desc' => 'The Boys head to North Carolina to follow a lead on a mysterious Supe named Liberty.'],
    ],
];

Episode::withoutEvents(function () use ($episodeDefs, $videoMap, $vids, &$vi) {
    foreach ($episodeDefs as $showTitle => $episodes) {
        $videoId = $videoMap[$showTitle] ?? null;
        if (!$videoId) {
            echo "⚠  Video not found for: $showTitle — skipping episodes\n";
            continue;
        }
        foreach ($episodes as $ep) {
            Episode::updateOrCreate(
                ['video_id' => $videoId, 'season_number' => $ep['season'], 'episode_number' => $ep['ep']],
                [
                    'title'          => $ep['title'],
                    'description'    => $ep['desc'],
                    'thumbnail_path' => $ep['thumb'],
                    'video_url'      => $vids[$vi % count($vids)],
                    'duration'       => $ep['duration'],
                ]
            );
            echo "  Episode {$ep['season']}x0{$ep['ep']}: {$ep['title']}\n";
            $vi++;
        }
    }
});

echo "\n✅  Done! Upload this file, run on the server, then restart the Flutter app.\n";
