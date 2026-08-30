<?php

namespace Database\Seeders;

use App\Models\Episode;
use App\Models\Video;
use App\Support\InternationalPosterCatalog;
use App\Support\ThumbnailUrl;
use App\Services\CatalogCache;
use Illuminate\Database\Seeder;

class FixBrokenThumbnailsSeeder extends Seeder
{
    /**
     * Repair video + episode posters that 404/403 or were seeded with wrong art.
     */
    public function run(): void
    {
        $videoFixed = 0;

        foreach (InternationalPosterCatalog::allPosters() as $title => $thumbnail) {
            $videoFixed += Video::where('title', $title)->update(['thumbnail_path' => $thumbnail]);
        }

        $googleSamples = [
            'Sintel' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/Sintel.jpg',
            'Big Buck Bunny' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/BigBuckBunny.jpg',
            'Tears of Steel' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/TearsOfSteel.jpg',
            'Elephants Dream' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ElephantsDream.jpg',
            'For Bigger Blazes' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerBlazes.jpg',
            'For Bigger Escapes' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerEscapes.jpg',
            'For Bigger Fun' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerFun.jpg',
            'For Bigger Joyrides' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerJoyrides.jpg',
            'For Bigger Meltdowns' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerMeltdowns.jpg',
            'Subaru Outback On Street And Dirt' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/SubaruOutbackOnStreetAndDirt.jpg',
        ];

        foreach ($googleSamples as $title => $thumbnail) {
            $videoFixed += Video::where('title', $title)->update(['thumbnail_path' => $thumbnail]);
        }

        // Indian TV — force YouTube episode art when show poster is empty or stale
        $indianShows = [
            "India's Got Latent (Season 2)" => 'https://i.ytimg.com/vi/eHTXQW58WhA/hqdefault.jpg',
            'Laughter Chefs (Season 3)' => 'https://i.ytimg.com/vi/_0pLMmIlc8o/hqdefault.jpg',
            'Dr. Aarambhi' => 'https://i.ytimg.com/vi/snAW573eMsw/hqdefault.jpg',
            'Parineeti' => 'https://i.ytimg.com/vi/6MqoiKASsUE/hqdefault.jpg',
            'Byomkesh Bakshi' => 'https://i.ytimg.com/vi/dpdo8t2F8cQ/hqdefault.jpg',
        ];

        foreach ($indianShows as $title => $thumbnail) {
            $videoFixed += Video::where('title', $title)->update(['thumbnail_path' => $thumbnail]);
        }

        // Normalize any remaining blocked Google / dead TMDB paths in DB
        Video::query()
            ->whereNotNull('thumbnail_path')
            ->get()
            ->each(function (Video $video) {
                $raw = $video->getRawOriginal('thumbnail_path');
                $fixed = ThumbnailUrl::normalize($raw);
                if ($fixed !== $raw) {
                    $video->update(['thumbnail_path' => $fixed]);
                }
            });

        $episodeFixed = $this->fixEpisodeThumbnails();

        CatalogCache::flushCatalog();

        if ($this->command) {
            $this->command->info("Poster repair: {$videoFixed} video rows touched, {$episodeFixed} episode rows updated.");
        }
    }

    private function fixEpisodeThumbnails(): int
    {
        $count = 0;

        Episode::query()
            ->with('video:id,title')
            ->whereNotNull('thumbnail_path')
            ->chunkById(100, function ($episodes) use (&$count) {
                foreach ($episodes as $episode) {
                    $seriesTitle = $episode->video?->title;
                    $raw = $episode->getRawOriginal('thumbnail_path');
                    $fixed = ThumbnailUrl::normalize($raw);

                    if ($seriesTitle) {
                        $fromCatalog = InternationalPosterCatalog::episodeStill(
                            $seriesTitle,
                            (int) $episode->season_number,
                            (int) $episode->episode_number
                        );
                        if ($fromCatalog && $fromCatalog !== $raw) {
                            $fixed = $fromCatalog;
                        }
                    }

                    if ($fixed !== $raw) {
                        $episode->update(['thumbnail_path' => $fixed]);
                        $count++;
                    }
                }
            });

        // YouTube episode stills: ensure i.ytimg.com from video id when path is empty
        Episode::query()
            ->where(function ($q) {
                $q->whereNull('thumbnail_path')->orWhere('thumbnail_path', '');
            })
            ->where('video_url', 'like', '%youtube.com/watch?v=%')
            ->chunkById(50, function ($episodes) use (&$count) {
                foreach ($episodes as $episode) {
                    if (preg_match('/[?&]v=([A-Za-z0-9_-]{11})/', $episode->video_url, $m)) {
                        $episode->update([
                            'thumbnail_path' => 'https://i.ytimg.com/vi/'.$m[1].'/hqdefault.jpg',
                        ]);
                        $count++;
                    }
                }
            });

        return $count;
    }
}
