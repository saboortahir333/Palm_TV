<?php

namespace Database\Seeders;

use App\Models\Category;
use App\Models\Video;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class ContentSeeder extends Seeder
{
    /**
     * Run the database seeds.
     *
     * @return void
     */
    public function run()
    {
        // 1. Create Categories
        $categories = [
            ['name' => 'Featured Movies', 'type' => 'movie'],
            ['name' => 'Trending Series', 'type' => 'series'],
            ['name' => 'Clips', 'type' => 'clip'], // Specially for our endless clips feed!
            ['name' => 'Documentaries', 'type' => 'movie'],
        ];

        $categoryMap = [];
        foreach ($categories as $cat) {
            $created = Category::firstOrCreate(['name' => $cat['name']], $cat);
            $categoryMap[$cat['name']] = $created->id;
        }

        // 2. Video Data
        $videos = [
            // Featured Movies
            [
                'category_id' => $categoryMap['Featured Movies'],
                'title' => 'Inception',
                'description' => 'A thief who steals corporate secrets through the use of dream-sharing technology is given the inverse task of planting an idea into the mind of a C.E.O.',
                'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg',
                'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
                'duration' => 634,
                'is_featured' => true,
            ],
            [
                'category_id' => $categoryMap['Featured Movies'],
                'title' => 'Interstellar',
                'description' => 'A team of explorers travel through a wormhole in space in an attempt to ensure humanity\'s survival.',
                'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg',
                'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
                'duration' => 634,
                'is_featured' => true,
            ],
            [
                'category_id' => $categoryMap['Featured Movies'],
                'title' => 'Sintel',
                'description' => 'A lonely young woman, Sintel, helps and befriends a dragon, whom she calls Scales.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/Sintel.jpg',
                'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
                'duration' => 634,
                'is_featured' => true,
            ],
            [
                'category_id' => $categoryMap['Featured Movies'],
                'title' => 'Big Buck Bunny',
                'description' => 'A large and lovable rabbit deals with three tiny bullies, led by a flying squirrel, who are determined to squelch his happiness.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/BigBuckBunny.jpg',
                'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
                'duration' => 634,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Featured Movies'],
                'title' => 'Tears of Steel',
                'description' => 'In an apocalyptic future, a group of soldiers and scientists takes refuge in Amsterdam.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/TearsOfSteel.jpg',
                'video_url' => 'https://test-streams.mux.dev/test_001/stream.m3u8',
                'duration' => 600,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Featured Movies'],
                'title' => 'The Dark Knight',
                'description' => 'When the menace known as the Joker wreaks havoc and chaos on the people of Gotham, Batman must accept one of the greatest psychological and physical tests of his ability to fight injustice.',
                'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/qJ2tW6WMUDux911r6m7haRef0WH.jpg',
                'video_url' => 'https://test-streams.mux.dev/test_001/stream.m3u8',
                'duration' => 600,
                'is_featured' => false,
            ],
            // Trending Series
            [
                'category_id' => $categoryMap['Trending Series'],
                'title' => 'Breaking Bad',
                'description' => 'A high school chemistry teacher diagnosed with inoperable lung cancer turns to manufacturing and selling methamphetamine in order to secure his family\'s future.',
                'thumbnail_path' => 'https://static.tvmaze.com/uploads/images/original_untouched/501/1253519.jpg',
                'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
                'video_type' => 'series',
                'duration' => null,
                'is_featured' => true,
            ],
            [
                'category_id' => $categoryMap['Trending Series'],
                'title' => 'Stranger Things',
                'description' => 'When a young boy vanishes, a small town uncovers a mystery involving secret experiments, terrifying supernatural forces, and one strange little girl.',
                'thumbnail_path' => 'https://static.tvmaze.com/uploads/images/original_untouched/595/1489169.jpg',
                'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
                'video_type' => 'series',
                'duration' => null,
                'is_featured' => true,
            ],
            [
                'category_id' => $categoryMap['Trending Series'],
                'title' => 'The Boys',
                'description' => 'A group of vigilantes set out to take down corrupt superheroes who abuse their superpowers.',
                'thumbnail_path' => 'https://static.tvmaze.com/uploads/images/original_untouched/619/1547768.jpg',
                'video_url' => 'https://test-streams.mux.dev/test_001/stream.m3u8',
                'video_type' => 'series',
                'duration' => null,
                'is_featured' => true,
            ],
            [
                'category_id' => $categoryMap['Trending Series'],
                'title' => 'Elephants Dream',
                'description' => 'Two strange characters explore a capricious machine in an industrial surrealist world.',
                'thumbnail_path' => 'https://storage.googleapis.com/gtv-videos-bucket/sample/images/ElephantsDream.jpg',
                'video_url' => 'https://test-streams.mux.dev/test_001/stream.m3u8',
                'video_type' => 'series',
                'duration' => null,
                'is_featured' => false,
            ],
            // Documentaries
            [
                'category_id' => $categoryMap['Documentaries'],
                'title' => 'Planet Earth II',
                'description' => 'David Attenborough returns in this breathtaking documentary showcasing life on Planet Earth.',
                'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/5maYKYzWpE68ycxGh1luu4P2LOS.jpg',
                'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
                'duration' => 634,
                'is_featured' => true,
            ],
            [
                'category_id' => $categoryMap['Documentaries'],
                'title' => 'Cosmos: A Spacetime Odyssey',
                'description' => 'An exploration of our discovery of the laws of nature and coordinates in space and time.',
                'thumbnail_path' => 'https://image.tmdb.org/t/p/w500/5o07ps0QZ0bNoRYxTn9cPdRWlUu.jpg',
                'video_url' => 'https://test-streams.mux.dev/test_001/stream.m3u8',
                'duration' => 600,
                'is_featured' => false,
            ],
            // Clips (Fast Laughs style short videos)
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'Epic Action Sequence',
                'description' => 'High speed car chase and explosions.',
                'thumbnail_path' => 'https://picsum.photos/seed/palm-clip-action/720/1280',
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-5s.mp4',
                'video_type' => 'clip',
                'duration' => 15,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'Comedy Standup Short',
                'description' => 'Hilarious moment from a top comedian.',
                'thumbnail_path' => 'https://picsum.photos/seed/palm-clip-comedy/720/1280',
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
                'duration' => 60,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'Wild Nature Catch',
                'description' => 'Incredible moment captured in the wild.',
                'thumbnail_path' => 'https://picsum.photos/seed/palm-clip-nature/720/1280',
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
                'duration' => 15,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'Intense Drama Moment',
                'description' => 'A pivotal scene from an award-winning series.',
                'thumbnail_path' => 'https://picsum.photos/seed/palm-clip-drama/720/1280',
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-5s.mp4',
                'duration' => 15,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'Street Racing Drift',
                'description' => 'Amazing drifting skills on the street.',
                'thumbnail_path' => 'https://picsum.photos/seed/palm-clip-racing/720/1280',
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-20s.mp4',
                'duration' => 9,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'For Bigger Blazes',
                'description' => 'Sample clip — For Bigger Blazes.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerBlazes.jpg',
                'video_url' => 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
                'duration' => 15,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'For Bigger Escapes',
                'description' => 'Sample clip — For Bigger Escapes.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerEscapes.jpg',
                'video_url' => 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4',
                'duration' => 15,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'For Bigger Fun',
                'description' => 'Sample clip — For Bigger Fun.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerFun.jpg',
                'video_url' => 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerFun.mp4',
                'duration' => 60,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'For Bigger Joyrides',
                'description' => 'Sample clip — For Bigger Joyrides.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerJoyrides.jpg',
                'video_url' => 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerJoyrides.mp4',
                'duration' => 15,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'For Bigger Meltdowns',
                'description' => 'Sample clip — For Bigger Meltdowns.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerMeltdowns.jpg',
                'video_url' => 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerMeltdowns.mp4',
                'duration' => 15,
                'is_featured' => false,
            ],
            [
                'category_id' => $categoryMap['Clips'],
                'title' => 'Subaru Outback On Street And Dirt',
                'description' => 'Sample clip — Subaru Outback on street and dirt.',
                'thumbnail_path' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/SubaruOutbackOnStreetAndDirt.jpg',
                'video_url' => 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/SubaruOutbackOnStreetAndDirt.mp4',
                'duration' => 30,
                'is_featured' => false,
            ],
        ];

        foreach ($videos as $video) {
            $categoryName = array_search($video['category_id'], $categoryMap, true);
            $defaultType = match ($categoryName) {
                'Trending Series' => 'series',
                'Clips' => 'clip',
                default => 'vod',
            };

            Video::updateOrCreate(
                ['title' => $video['title']],
                array_merge($video, [
                    'video_type' => $video['video_type'] ?? $defaultType,
                    'is_active' => true,
                ])
            );
        }
    }
}
