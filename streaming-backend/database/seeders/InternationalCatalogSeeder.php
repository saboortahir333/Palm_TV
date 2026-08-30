<?php

namespace Database\Seeders;

use App\Models\Category;
use App\Models\Episode;
use App\Models\Video;
use App\Services\CatalogCache;
use App\Support\InternationalPosterCatalog;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Http;

/**
 * International movies & series catalog (US/UK/global — not Indian).
 *
 * Posters: verified TMDB (movies) + TVMaze (series/docs). Episode stills from
 * TVMaze when available, otherwise the series poster.
 */
class InternationalCatalogSeeder extends Seeder
{
    private const HLS_FEATURE = 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';

    private const HLS_ALT = 'https://test-streams.mux.dev/test_001/stream.m3u8';

    /** @var list<string> */
    private array $episodeSampleUrls = [
        'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
        'https://media.w3.org/2010/05/sintel/trailer.mp4',
        'https://www.w3schools.com/html/mov_bbb.mp4',
    ];

    private int $episodeUrlIndex = 0;

    /** @var array<string, array<int, array<string, mixed>>> */
    private array $tvmazeEpisodeCache = [];

    public function run(): void
    {
        $catMap = $this->ensureCategories();

        $this->cleanupLegacyEntries();

        $videoDefs = array_merge(
            $this->featuredMovies($catMap['Featured Movies']),
            $this->trendingMovies($catMap['Trending Movies']),
            $this->trendingSeries($catMap['Trending Series']),
            $this->documentaries($catMap['Documentaries']),
            $this->shortClips($catMap['Clips']),
        );

        $videoMap = [];
        $created = 0;
        $updated = 0;

        Video::withoutEvents(function () use ($videoDefs, &$videoMap, &$created, &$updated) {
            foreach ($videoDefs as $def) {
                $record = Video::updateOrCreate(['title' => $def['title']], $def);
                $record->wasRecentlyCreated ? $created++ : $updated++;
                $videoMap[$def['title']] = $record->id;
            }
        });

        $episodeCount = $this->seedEpisodes($videoMap);

        // Force-correct any poster that was wrong from an earlier seed run.
        foreach (InternationalPosterCatalog::allPosters() as $title => $poster) {
            Video::where('title', $title)->update(['thumbnail_path' => $poster]);
        }

        CatalogCache::flushCatalog();

        if ($this->command) {
            $this->command->info("Upserted {$created} new + {$updated} updated videos, {$episodeCount} episodes.");
        }
    }

    private function cleanupLegacyEntries(): void
    {
        Video::query()
            ->whereIn('title', ['Stranger', 'The Crown Season 5'])
            ->update(['is_active' => false]);
    }

    /** @return array<string, int> */
    private function ensureCategories(): array
    {
        $map = [];
        foreach ([
            ['name' => 'Featured Movies', 'type' => 'movie'],
            ['name' => 'Trending Movies', 'type' => 'movie'],
            ['name' => 'Trending Series', 'type' => 'series'],
            ['name' => 'Clips', 'type' => 'clip'],
            ['name' => 'Documentaries', 'type' => 'movie'],
        ] as $cat) {
            $record = Category::firstOrCreate(['name' => $cat['name']], $cat);
            $map[$cat['name']] = $record->id;
        }

        return $map;
    }

    /** @return list<array<string, mixed>> */
    private function featuredMovies(int $categoryId): array
    {
        return [
            $this->movie($categoryId, 'Inception',
                'A thief who steals corporate secrets through dream-sharing technology is given the inverse task of planting an idea into the mind of a C.E.O.',
                featured: true, duration: 8880),
            $this->movie($categoryId, 'Interstellar',
                'A team of explorers travel through a wormhole in space in an attempt to ensure humanity\'s survival.',
                featured: true, duration: 10140),
            $this->movie($categoryId, 'The Dark Knight',
                'Batman must accept one of the greatest tests of his ability to fight injustice when the Joker wreaks havoc on Gotham.',
                duration: 9120),
            $this->movie($categoryId, 'The Last House on the Left',
                'After kidnapping and torturing two teenage girls, a criminal gang unknowingly seeks refuge in the home of one of the victims\' parents.',
                featured: true, duration: 6840),
            $this->movie($categoryId, 'The Irishman',
                'An aging hitman reflects on his involvement with a mobster and the disappearance of Jimmy Hoffa.',
                duration: 12540),
            $this->movie($categoryId, 'Enola Holmes',
                'Sherlock Holmes\' spirited younger sister embarks on her own detective adventure to find her missing mother.',
                duration: 7380),
            $this->movie($categoryId, 'Army of the Dead',
                'A mercenary leads a team into Las Vegas after a zombie outbreak to pull off a heist in a quarantine zone.',
                duration: 8880),
        ];
    }

    /** @return list<array<string, mixed>> */
    private function trendingMovies(int $categoryId): array
    {
        return [
            $this->movie($categoryId, 'Extraction',
                'A black-market mercenary is hired to rescue the kidnapped son of an international crime lord.',
                featured: true, duration: 7020),
            $this->movie($categoryId, 'Red Notice',
                'An FBI profiler joins forces with the world\'s two most wanted art thieves in a globe-trotting caper.',
                featured: true, duration: 7080),
            $this->movie($categoryId, 'Don\'t Look Up',
                'Two astronomers go on a media tour to warn humanity of an approaching comet that will destroy Earth.',
                featured: true, duration: 8280),
            $this->movie($categoryId, 'Glass Onion: A Knives Out Mystery',
                'Tech billionaire Miles Bron invites his circle of friends for a murder mystery game on his private Greek island.',
                duration: 8340),
            $this->movie($categoryId, 'The Gray Man',
                'When the CIA\'s most skilled mercenary discovers dark agency secrets, a global manhunt begins.',
                duration: 7740),
            $this->movie($categoryId, 'Sintel',
                'A lonely young woman helps and befriends a dragon, whom she calls Scales.',
                duration: 8880),
            $this->movie($categoryId, 'Big Buck Bunny',
                'A large rabbit deals with three tiny bullies led by a flying squirrel.',
                duration: 600),
        ];
    }

    /** @return list<array<string, mixed>> */
    private function trendingSeries(int $categoryId): array
    {
        $defs = [
            ['Breaking Bad', 'A chemistry teacher diagnosed with cancer turns to manufacturing meth to secure his family\'s future.', true],
            ['Stranger Things', 'When a young boy vanishes, a small town uncovers secret experiments and supernatural forces.', true],
            ['The Boys', 'Vigilantes set out to take down corrupt superheroes who abuse their superpowers.', true],
            ['Wednesday', 'Wednesday Addams investigates a murder spree while mastering her psychic ability at Nevermore Academy.', true],
            ['Squid Game', 'Hundreds of cash-strapped players accept a strange invitation to compete in deadly children\'s games.', true],
            ['Money Heist', 'A criminal mastermind recruits eight people for an ambitious multi-day heist on the Royal Mint of Spain.', true],
            ['Ozark', 'A financial adviser drags his family from Chicago to the Missouri Ozarks to launder money for a drug cartel.', true],
            ['The Witcher', 'Geralt of Rivia, a mutated monster hunter, struggles to find his place in a world where people are often more wicked than beasts.', true],
            ['The Crown', 'Follows the political rivalries and romance of Queen Elizabeth II\'s reign.', true, 'GB'],
            ['Black Mirror', 'An anthology series exploring a twisted, high-tech multiverse.', true, 'GB'],
            ['Narcos', 'The true story of Colombia\'s infamously violent drug cartels.', false],
            ['You', 'A dangerously charming bookstore manager becomes obsessed with a graduate-school student.', false],
            ['Lucifer', 'The Devil abandons Hell for Los Angeles and opens a nightclub while moonlighting as an LAPD consultant.', false],
            ['Dark', 'A family saga with a supernatural twist in a German town where children disappear.', false],
            ['Peaky Blinders', 'A gangster family epic set in 1900s England.', false, 'GB'],
        ];

        $out = [];
        foreach ($defs as $def) {
            $out[] = $this->series(
                $categoryId,
                $def[0],
                $def[1],
                featured: $def[2],
                region: $def[3] ?? 'US',
            );
        }

        return $out;
    }

    /** @return list<array<string, mixed>> */
    private function documentaries(int $categoryId): array
    {
        return [
            $this->movie($categoryId, 'Planet Earth II',
                'David Attenborough returns with breathtaking footage of life on Planet Earth across unique habitats.',
                featured: true, duration: 3600),
            $this->movie($categoryId, 'Our Planet',
                'Documentary series focusing on the breadth of diversity of habitats around the world.',
                featured: true, duration: 3000),
            $this->movie($categoryId, 'Cosmos: A Spacetime Odyssey',
                'An exploration of our discovery of the laws of nature and coordinates in space and time.',
                duration: 3600),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function movie(
        int $categoryId,
        string $title,
        string $description,
        bool $featured = false,
        int $duration = 7200,
        string $region = 'US',
        string $language = 'en',
    ): array {
        return [
            'category_id' => $categoryId,
            'title' => $title,
            'description' => $description,
            'thumbnail_path' => $this->poster($title),
            'video_url' => self::HLS_FEATURE,
            'video_type' => 'vod',
            'duration' => $duration,
            'content_region' => $region,
            'content_language' => $language,
            'is_featured' => $featured,
            'is_active' => true,
            'is_premium' => false,
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function series(
        int $categoryId,
        string $title,
        string $description,
        bool $featured = false,
        string $region = 'US',
        string $language = 'en',
    ): array {
        return [
            'category_id' => $categoryId,
            'title' => $title,
            'description' => $description,
            'thumbnail_path' => $this->poster($title),
            'video_url' => self::HLS_ALT,
            'video_type' => 'series',
            'duration' => null,
            'content_region' => $region,
            'content_language' => $language,
            'is_featured' => $featured,
            'is_active' => true,
            'is_premium' => false,
        ];
    }

    private function poster(string $title): string
    {
        return InternationalPosterCatalog::posterForTitle($title)
            ?? 'https://image.tmdb.org/t/p/w500/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg';
    }

    /** @param array<string, int> $videoMap */
    private function seedEpisodes(array $videoMap): int
    {
        $episodeDefs = [
            'Breaking Bad' => [
                ['s' => 1, 'e' => 1, 'title' => 'Pilot', 'desc' => 'Walter White is diagnosed with inoperable lung cancer.'],
                ['s' => 1, 'e' => 2, 'title' => "Cat's in the Bag...", 'desc' => 'Walter and Jesse dispose of bodies from a failed deal.'],
                ['s' => 1, 'e' => 3, 'title' => "...and the Bag's in the River", 'desc' => 'Walter deals with captive Krazy-8.'],
                ['s' => 1, 'e' => 4, 'title' => 'Cancer Man', 'desc' => 'Walter tells his family about the cancer.'],
            ],
            'Stranger Things' => [
                ['s' => 1, 'e' => 1, 'title' => 'Chapter One: The Vanishing of Will Byers', 'desc' => 'Will sees something terrifying on his way home.'],
                ['s' => 1, 'e' => 2, 'title' => 'Chapter Two: The Weirdo on Maple Street', 'desc' => 'The boys try to talk to the girl from the woods.'],
                ['s' => 1, 'e' => 3, 'title' => 'Chapter Three: Holly, Jolly', 'desc' => 'Joyce believes Will is communicating with her.'],
                ['s' => 1, 'e' => 4, 'title' => 'Chapter Four: The Body', 'desc' => 'Joyce refuses to believe Will is dead.'],
            ],
            'The Boys' => [
                ['s' => 1, 'e' => 1, 'title' => 'The Name of the Game', 'desc' => 'Hughie vows revenge after a Supe kills his girlfriend.'],
                ['s' => 1, 'e' => 2, 'title' => 'Cherry', 'desc' => 'The team deals with Translucent.'],
                ['s' => 1, 'e' => 3, 'title' => 'Get Some', 'desc' => 'A lead on A-Train\'s Compound V supply.'],
                ['s' => 1, 'e' => 4, 'title' => 'The Female of the Species', 'desc' => 'Hughie goes on a date with Annie.'],
            ],
            'Wednesday' => [
                ['s' => 1, 'e' => 1, 'title' => 'Wednesday\'s Child Is Full of Woe', 'desc' => 'Wednesday arrives at Nevermore Academy.'],
                ['s' => 1, 'e' => 2, 'title' => 'Woe Is the Loneliest Number', 'desc' => 'Wednesday investigates the monster attacks.'],
                ['s' => 1, 'e' => 3, 'title' => 'Friend or Woe', 'desc' => 'Secrets from the past resurface.'],
                ['s' => 1, 'e' => 4, 'title' => 'Woe What a Night', 'desc' => 'The Rave\'n dance approaches.'],
            ],
            'Squid Game' => [
                ['s' => 1, 'e' => 1, 'title' => 'Red Light, Green Light', 'desc' => 'Players compete in the first deadly game.'],
                ['s' => 1, 'e' => 2, 'title' => 'Hell', 'desc' => 'Tensions rise after the first elimination.'],
                ['s' => 1, 'e' => 3, 'title' => 'The Man with the Umbrella', 'desc' => 'Alliances form before the next game.'],
                ['s' => 1, 'e' => 4, 'title' => 'Stick to the Team', 'desc' => 'Teams are tested in a tug-of-war.'],
            ],
            'Money Heist' => [
                ['s' => 1, 'e' => 1, 'title' => 'Efectuar lo acordado', 'desc' => 'The Professor recruits eight specialists.'],
                ['s' => 1, 'e' => 2, 'title' => 'Imprudencias letales', 'desc' => 'The heist begins inside the Mint.'],
                ['s' => 1, 'e' => 3, 'title' => 'Errar al disparar', 'desc' => 'Police surround the building.'],
                ['s' => 1, 'e' => 4, 'title' => 'Caballo de Troya', 'desc' => 'The crew executes the Professor\'s plan.'],
            ],
            'Ozark' => [
                ['s' => 1, 'e' => 1, 'title' => 'Sugarwood', 'desc' => 'The Byrdes relocate to the Ozarks.'],
                ['s' => 1, 'e' => 2, 'title' => 'Blue Cat', 'desc' => 'Marty searches for a local business to launder through.'],
                ['s' => 1, 'e' => 3, 'title' => 'My Dripping Sleep', 'desc' => 'The cartel applies pressure.'],
                ['s' => 1, 'e' => 4, 'title' => 'Tonight We Improvise', 'desc' => 'A deal goes sideways.'],
            ],
            'The Witcher' => [
                ['s' => 1, 'e' => 1, 'title' => 'The End\'s Beginning', 'desc' => 'Geralt hunts a monster in Blaviken.'],
                ['s' => 1, 'e' => 2, 'title' => 'Four Marks', 'desc' => 'Yennefer\'s path to power begins.'],
                ['s' => 1, 'e' => 3, 'title' => 'Betrayer Moon', 'desc' => 'Geralt faces a striga curse.'],
                ['s' => 1, 'e' => 4, 'title' => 'Of Banquets, Bastards and Burials', 'desc' => 'Destinies converge at a royal banquet.'],
            ],
            'The Crown' => [
                ['s' => 1, 'e' => 1, 'title' => 'Wolferton Splash', 'desc' => 'Elizabeth learns her father has died.'],
                ['s' => 1, 'e' => 2, 'title' => 'Hyde Park Corner', 'desc' => 'Elizabeth becomes Queen.'],
                ['s' => 1, 'e' => 3, 'title' => 'Windsor', 'desc' => 'Churchill faces a health crisis.'],
                ['s' => 1, 'e' => 4, 'title' => 'Act of God', 'desc' => 'London is engulfed by deadly smog.'],
            ],
            'Black Mirror' => [
                ['s' => 1, 'e' => 1, 'title' => 'The National Anthem', 'desc' => 'The Prime Minister faces an impossible demand.'],
                ['s' => 2, 'e' => 1, 'title' => 'Be Right Back', 'desc' => 'A woman tries a service that brings back her dead partner.'],
                ['s' => 3, 'e' => 1, 'title' => 'Nosedive', 'desc' => 'A woman obsesses over her social rating.'],
                ['s' => 4, 'e' => 1, 'title' => 'USS Callister', 'desc' => 'A programmer creates a dark virtual world.'],
            ],
            'Narcos' => [
                ['s' => 1, 'e' => 1, 'title' => 'Descenso', 'desc' => 'Pablo Escobar rises in the cocaine trade.'],
                ['s' => 1, 'e' => 2, 'title' => 'The Sword of Simón Bolivar', 'desc' => 'The DEA joins the hunt.'],
                ['s' => 1, 'e' => 3, 'title' => 'The Men of Always', 'desc' => 'Escobar targets politicians.'],
                ['s' => 1, 'e' => 4, 'title' => 'The Palace in Flames', 'desc' => 'Violence escalates in Colombia.'],
            ],
            'You' => [
                ['s' => 1, 'e' => 1, 'title' => 'Pilot', 'desc' => 'Joe becomes obsessed with Beck.'],
                ['s' => 1, 'e' => 2, 'title' => 'The Last Girl', 'desc' => 'Joe inserts himself into Beck\'s life.'],
                ['s' => 1, 'e' => 3, 'title' => 'Maybe', 'desc' => 'Jealousy turns dangerous.'],
            ],
            'Lucifer' => [
                ['s' => 1, 'e' => 1, 'title' => 'Pilot', 'desc' => 'Lucifer helps the LAPD solve a murder.'],
                ['s' => 1, 'e' => 2, 'title' => 'Lucifer, Stay. Good Devil.', 'desc' => 'Lucifer and Chloe investigate a kidnapper.'],
                ['s' => 1, 'e' => 3, 'title' => 'The Would-Be Prince of Darkness', 'desc' => 'A comedian is murdered at Lux.'],
            ],
            'Dark' => [
                ['s' => 1, 'e' => 1, 'title' => 'Secrets', 'desc' => 'A child vanishes in Winden.'],
                ['s' => 1, 'e' => 2, 'title' => 'Lies', 'desc' => 'The search intensifies across timelines.'],
                ['s' => 1, 'e' => 3, 'title' => 'Past and Present', 'desc' => 'Connections between families emerge.'],
            ],
            'Peaky Blinders' => [
                ['s' => 1, 'e' => 1, 'title' => 'Episode 1', 'desc' => 'The Shelby gang intercepts stolen guns.'],
                ['s' => 1, 'e' => 2, 'title' => 'Episode 2', 'desc' => 'Inspector Campbell arrives in Birmingham.'],
                ['s' => 1, 'e' => 3, 'title' => 'Episode 3', 'desc' => 'Tommy negotiates with dangerous allies.'],
            ],
        ];

        $count = 0;

        Episode::withoutEvents(function () use ($episodeDefs, $videoMap, &$count) {
            foreach ($episodeDefs as $showTitle => $episodes) {
                $videoId = $videoMap[$showTitle] ?? null;
                if (! $videoId) {
                    continue;
                }

                foreach ($episodes as $ep) {
                    $thumb = InternationalPosterCatalog::episodeStill($showTitle, $ep['s'], $ep['e'])
                        ?? $this->tvmazeEpisodeImage($showTitle, $ep['s'], $ep['e'])
                        ?? $this->poster($showTitle);

                    Episode::updateOrCreate(
                        [
                            'video_id' => $videoId,
                            'season_number' => $ep['s'],
                            'episode_number' => $ep['e'],
                        ],
                        [
                            'title' => $ep['title'],
                            'description' => $ep['desc'],
                            'thumbnail_path' => $thumb,
                            'video_url' => $this->nextEpisodeSampleUrl(),
                            'duration' => 3600,
                        ]
                    );
                    $count++;
                }
            }
        });

        return $count;
    }

    private function tvmazeEpisodeImage(string $showTitle, int $season, int $episode): ?string
    {
        if (! isset($this->tvmazeEpisodeCache[$showTitle])) {
            try {
                $response = Http::timeout(8)->get('https://api.tvmaze.com/singlesearch/shows', [
                    'q' => $showTitle,
                    'embed' => 'episodes',
                ]);
                if ($response->successful()) {
                    $this->tvmazeEpisodeCache[$showTitle] = $response->json('_embedded.episodes') ?? [];
                } else {
                    $this->tvmazeEpisodeCache[$showTitle] = [];
                }
            } catch (\Throwable) {
                $this->tvmazeEpisodeCache[$showTitle] = [];
            }
        }

        foreach ($this->tvmazeEpisodeCache[$showTitle] as $row) {
            if ((int) ($row['season'] ?? 0) === $season
                && (int) ($row['number'] ?? 0) === $episode) {
                $original = $row['image']['original'] ?? null;
                if (is_string($original) && $original !== '') {
                    return $original;
                }
            }
        }

        return null;
    }

    private function nextEpisodeSampleUrl(): string
    {
        $url = $this->episodeSampleUrls[$this->episodeUrlIndex % count($this->episodeSampleUrls)];
        $this->episodeUrlIndex++;

        return $url;
    }

    /** @return list<array<string, mixed>> */
    private function shortClips(int $categoryId): array
    {
        $samples = [
            ['Epic Action Sequence', 'High speed car chase and explosions.', 15],
            ['Comedy Standup Short', 'Hilarious moment from a top comedian.', 60],
            ['Wild Nature Catch', 'Incredible moment captured in the wild.', 15],
            ['Street Racing Drift', 'Amazing drifting skills on the street.', 9],
            ['For Bigger Blazes', 'Sample clip — For Bigger Blazes.', 15],
            ['For Bigger Escapes', 'Sample clip — For Bigger Escapes.', 15],
            ['For Bigger Fun', 'Sample clip — For Bigger Fun.', 60],
            ['For Bigger Joyrides', 'Sample clip — For Bigger Joyrides.', 15],
        ];

        $urls = [
            'https://samplelib.com/lib/preview/mp4/sample-5s.mp4',
            'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
            'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
            'https://samplelib.com/lib/preview/mp4/sample-20s.mp4',
            'https://samplelib.com/lib/preview/mp4/sample-30s.mp4',
            'https://www.w3schools.com/html/mov_bbb.mp4',
            'https://samplelib.com/lib/preview/mp4/sample-5s.mp4',
            'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
        ];

        $thumbs = [
            'https://picsum.photos/seed/palm-clip-action/720/1280',
            'https://picsum.photos/seed/palm-clip-comedy/720/1280',
            'https://picsum.photos/seed/palm-clip-nature/720/1280',
            'https://picsum.photos/seed/palm-clip-racing/720/1280',
            'https://picsum.photos/seed/palm-clip-blazes/720/1280',
            'https://picsum.photos/seed/palm-clip-escapes/720/1280',
            'https://picsum.photos/seed/palm-clip-fun/720/1280',
            'https://picsum.photos/seed/palm-clip-joy/720/1280',
        ];

        $out = [];
        foreach ($samples as $i => [$title, $description, $duration]) {
            $out[] = [
                'category_id' => $categoryId,
                'title' => $title,
                'description' => $description,
                'thumbnail_path' => $thumbs[$i % count($thumbs)],
                'video_url' => $urls[$i % count($urls)],
                'video_type' => 'clip',
                'duration' => $duration,
                'is_featured' => false,
                'is_active' => true,
            ];
        }

        return $out;
    }
}
