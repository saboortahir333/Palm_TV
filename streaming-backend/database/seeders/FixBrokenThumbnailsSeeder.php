<?php

namespace Database\Seeders;

use App\Models\Video;
use App\Support\ThumbnailUrl;
use Illuminate\Database\Seeder;

class FixBrokenThumbnailsSeeder extends Seeder
{
    /**
     * Correct posters that 404/403 on the live API (Interstellar, Sintel, Google samples).
     */
    public function run(): void
    {
        $byTitle = [
            'Interstellar' => 'https://image.tmdb.org/t/p/w500/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg',
            'Sintel' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/Sintel.jpg',
            'Tears of Steel' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/TearsOfSteel.jpg',
            'Big Buck Bunny' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/BigBuckBunny.jpg',
            'Elephants Dream' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ElephantsDream.jpg',
            'For Bigger Blazes' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerBlazes.jpg',
            'For Bigger Escapes' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerEscapes.jpg',
            'For Bigger Fun' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerFun.jpg',
            'For Bigger Joyrides' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerJoyrides.jpg',
            'For Bigger Meltdowns' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/ForBiggerMeltdowns.jpg',
            'Subaru Outback On Street And Dirt' => 'https://storage.cloud.google.com/gtv-videos-bucket/sample/images/SubaruOutbackOnStreetAndDirt.jpg',
        ];

        foreach ($byTitle as $title => $thumbnail) {
            Video::where('title', $title)->update(['thumbnail_path' => $thumbnail]);
        }

        // Catch any remaining Google sample posters still on the blocked host
        Video::query()
            ->whereNotNull('thumbnail_path')
            ->where(function ($q) {
                $q->where('thumbnail_path', 'like', '%commondatastorage.googleapis.com%')
                    ->orWhere('thumbnail_path', 'like', '%gEU2QniE6E77NI6lCU6MvrIdlsR.jpg%');
            })
            ->get()
            ->each(function (Video $video) {
                $fixed = ThumbnailUrl::normalize($video->thumbnail_path);
                if ($fixed !== $video->thumbnail_path) {
                    $video->update(['thumbnail_path' => $fixed]);
                }
            });
    }
}
