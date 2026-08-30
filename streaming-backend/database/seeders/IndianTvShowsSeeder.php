<?php

namespace Database\Seeders;

use App\Models\Category;
use App\Models\Episode;
use App\Models\Video;
use App\Services\CatalogCache;
use Illuminate\Database\Seeder;

/**
 * Free / license-free Indian catalog via official YouTube full-episode uploads.
 *
 * 2025–2026 titles use channels that publish full episodes for free viewing
 * (Samay Raina, Colors TV, Colors Rishtey). Played in-app via YouTube embed.
 *
 * NOT Netflix/Prime exclusives without a commercial license.
 */
class IndianTvShowsSeeder extends Seeder
{
    public function run(): void
    {
        $category = Category::firstOrCreate(
            ['name' => 'Indian TV Shows'],
            ['type' => 'series']
        );

        $legacyTitles = [
            'Licensed Indian Series (placeholder)',
            'Alliance of Trust',
            'The Betrayers India',
            'Lock Inn Challenge',
            'Byomkesh Bakshi (Season 2 highlights)',
        ];
        Video::where('category_id', $category->id)
            ->whereIn('title', $legacyTitles)
            ->each(function (Video $video) {
                $video->episodes()->delete();
                $video->delete();
            });

        // ── 2026 reality (official free YouTube) ─────────────────────────
        $this->seedSeries($category->id, [
            'title' => "India's Got Latent (Season 2)",
            'description' => '2026 comedy-reality hit hosted by Samay Raina. Official full episodes free on YouTube (simulcast with Netflix). Guest panels include Alia Bhatt, Karan Aujla, Tanmay Bhat and more.',
            'thumbnail_path' => 'https://i.ytimg.com/vi/eHTXQW58WhA/hqdefault.jpg',
            'is_featured' => true,
            'content_language' => 'hi',
        ], [
            ['n' => 1, 'title' => 'EP1 — Alia Bhatt, Sharvari, Ashish Solanki', 'id' => 'eHTXQW58WhA', 'dur' => 3560],
            ['n' => 2, 'title' => 'EP2 — Harssh Limbachiya, Kiku Sharda, Chandan Prabhakar', 'id' => 'c35fpGWqXnk', 'dur' => 3600],
            ['n' => 3, 'title' => 'EP3 — Raghu Ram, Vishal Dadlani, Tanmay Bhat, Yashraj', 'id' => 'aSR1tndcaLE', 'dur' => 3600],
            ['n' => 4, 'title' => 'EP4 — Karan Aujla, Tanmay Bhat, Gurleen Pannu, Rahul Dua', 'id' => 'B6NVvtIz9_Q', 'dur' => 3600],
        ]);

        $this->seedSeries($category->id, [
            'title' => 'Laughter Chefs (Season 3)',
            'description' => '2026 Colors TV celebrity cooking-comedy reality. Official full episodes from the Colors TV YouTube channel.',
            'thumbnail_path' => 'https://i.ytimg.com/vi/_0pLMmIlc8o/hqdefault.jpg',
            'is_featured' => true,
            'content_language' => 'hi',
        ], [
            ['n' => 11, 'title' => 'Partner Exchange Challenge', 'id' => '4Yzh-BivtdQ', 'dur' => 2700],
            ['n' => 14, 'title' => 'Chefs Get Genie Help', 'id' => 'l2mymL_Axek', 'dur' => 2700],
            ['n' => 71, 'title' => 'Quest for the Trophy Begins', 'id' => '_0pLMmIlc8o', 'dur' => 2700],
            ['n' => 72, 'title' => 'The Grand Finale', 'id' => '-cPJmxb2BZw', 'dur' => 2700],
        ]);

        // ── 2026 daily dramas (official Colors full episodes) ────────────
        $this->seedSeries($category->id, [
            'title' => 'Dr. Aarambhi',
            'description' => 'Current Colors TV medical-family drama (2026). Official full episodes from Colors TV on YouTube.',
            'thumbnail_path' => 'https://i.ytimg.com/vi/snAW573eMsw/hqdefault.jpg',
            'is_featured' => true,
            'content_language' => 'hi',
        ], [
            ['n' => 104, 'title' => 'Aarambhi Chases Vihaan\'s Kidnapper', 'id' => 'IU8OHtgcheo', 'dur' => 1260],
            ['n' => 160, 'title' => 'Aarambhi Refuses to Give Up', 'id' => 'snAW573eMsw', 'dur' => 1260],
        ]);

        $this->seedSeries($category->id, [
            'title' => 'Parineeti',
            'description' => 'Current Colors drama (2026). Official full episodes from Colors Rishtey on YouTube.',
            'thumbnail_path' => 'https://i.ytimg.com/vi/6MqoiKASsUE/hqdefault.jpg',
            'is_featured' => true,
            'content_language' => 'hi',
        ], [
            ['n' => 723, 'title' => 'Neeti & Pari Sense Something Strange', 'id' => 'DJu5sdi2qY8', 'dur' => 1260],
            ['n' => 837, 'title' => 'Bebe Asks Neeti to Ruin Pari\'s Life', 'id' => '6MqoiKASsUE', 'dur' => 1502],
        ]);

        // Classic DD kept for catalog depth but NOT featured (user prefers 2025/26).
        $this->seedSeries($category->id, [
            'title' => 'Byomkesh Bakshi',
            'description' => 'Classic Doordarshan detective series. Official DD National YouTube uploads.',
            'thumbnail_path' => 'https://i.ytimg.com/vi/dpdo8t2F8cQ/hqdefault.jpg',
            'is_featured' => false,
            'content_language' => 'hi',
        ], [
            ['n' => 1, 'title' => 'Satyanveshi', 'id' => 'dpdo8t2F8cQ', 'dur' => 2400],
            ['n' => 2, 'title' => 'Rastey Ka Kanta', 'id' => 'rCgJiDnT2Ws', 'dur' => 2400],
            ['n' => 3, 'title' => 'Seemant Heera', 'id' => 'Igj63T-rJpc', 'dur' => 2400],
            ['n' => 4, 'title' => 'Makdi ka Ras', 'id' => 'NSFFFTmZsy8', 'dur' => 2400],
        ]);

        CatalogCache::flushCatalog();
    }

    /**
     * @param  array<string, mixed>  $show
     * @param  list<array<string, mixed>>  $episodes
     */
    private function seedSeries(int $categoryId, array $show, array $episodes): void
    {
        $mapped = array_map(static function (array $ep) {
            return [
                'season_number' => 1,
                'episode_number' => $ep['n'],
                'title' => $ep['title'],
                'description' => 'Official free YouTube full episode · ' . $ep['title'],
                'video_url' => 'https://www.youtube.com/watch?v=' . $ep['id'],
                'thumbnail_path' => 'https://i.ytimg.com/vi/' . $ep['id'] . '/hqdefault.jpg',
                'duration' => $ep['dur'] ?? 1800,
            ];
        }, $episodes);

        $video = Video::withoutEvents(function () use ($categoryId, $show, $mapped) {
            return Video::updateOrCreate(
                [
                    'title' => $show['title'],
                    'category_id' => $categoryId,
                ],
                [
                    'description' => $show['description'],
                    'thumbnail_path' => $show['thumbnail_path'],
                    'video_type' => 'series',
                    'video_url' => $mapped[0]['video_url'] ?? null,
                    'content_region' => 'IN',
                    'content_language' => $show['content_language'] ?? 'hi',
                    'duration' => null,
                    'is_featured' => (bool) ($show['is_featured'] ?? false),
                    'is_active' => true,
                    'is_premium' => false,
                ]
            );
        });

        foreach ($mapped as $ep) {
            Episode::withoutEvents(function () use ($video, $ep) {
                Episode::updateOrCreate(
                    [
                        'video_id' => $video->id,
                        'season_number' => $ep['season_number'],
                        'episode_number' => $ep['episode_number'],
                    ],
                    [
                        'title' => $ep['title'],
                        'description' => $ep['description'],
                        'video_url' => $ep['video_url'],
                        'thumbnail_path' => $ep['thumbnail_path'] ?? null,
                        'duration' => $ep['duration'] ?? null,
                    ]
                );
            });
        }
    }
}
