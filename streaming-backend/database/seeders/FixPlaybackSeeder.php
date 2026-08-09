<?php

namespace Database\Seeders;

use App\Models\Video;
use App\Support\PlayableMediaUrl;
use Illuminate\Database\Seeder;

/**
 * Use adaptive HLS for feature titles so playback does not stutter on progressive
 * mega-file downloads (Blender MKV / Archive.org / FTP).
 */
class FixPlaybackSeeder extends Seeder
{
    public function run(): void
    {
        $hls = PlayableMediaUrl::HLS_FEATURE;
        $hlsAlt = PlayableMediaUrl::HLS_ALT;

        $updates = [
            'Interstellar' => ['video_url' => $hls, 'duration' => 634],
            'Inception' => ['video_url' => $hls, 'duration' => 634],
            'The Dark Knight' => ['video_url' => $hlsAlt, 'duration' => 600],
            'Sintel' => ['video_url' => $hls, 'duration' => 634],
            'Big Buck Bunny' => ['video_url' => $hls, 'duration' => 634],
            'Tears of Steel' => ['video_url' => $hlsAlt, 'duration' => 600],
            'Elephants Dream' => ['video_url' => $hlsAlt, 'duration' => 600],
            'Breaking Bad' => ['video_url' => $hls, 'duration' => 634],
            'Stranger Things' => ['video_url' => $hls, 'duration' => 634],
            'Stranger Things Season 3' => ['video_url' => $hls, 'duration' => 634],
            'The Boys' => ['video_url' => $hlsAlt, 'duration' => 600],
            'Planet Earth II' => ['video_url' => $hls, 'duration' => 634],
            'Cosmos: A Spacetime Odyssey' => ['video_url' => $hlsAlt, 'duration' => 600],
            'Epic Action Sequence' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
                'duration' => 15,
            ],
            'Comedy Standup Short' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-30s.mp4',
                'duration' => 30,
            ],
            'Wild Nature Catch' => [
                'video_url' => 'https://media.w3.org/2010/05/sintel/trailer.mp4',
                'duration' => 52,
            ],
            'Intense Drama Moment' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
                'duration' => 10,
            ],
            'Street Racing Drift' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-20s.mp4',
                'duration' => 20,
            ],
            'For Bigger Blazes' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
                'duration' => 10,
            ],
            'For Bigger Escapes' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
                'duration' => 15,
            ],
            'For Bigger Fun' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-20s.mp4',
                'duration' => 20,
            ],
            'For Bigger Joyrides' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-15s.mp4',
                'duration' => 15,
            ],
            'For Bigger Meltdowns' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-10s.mp4',
                'duration' => 10,
            ],
            'Subaru Outback On Street And Dirt' => [
                'video_url' => 'https://samplelib.com/lib/preview/mp4/sample-30s.mp4',
                'duration' => 30,
            ],
        ];

        foreach ($updates as $title => $data) {
            Video::where('title', $title)->update($data);
        }

        Video::query()
            ->where(function ($q) {
                $q->where('video_url', 'like', '%gtv-videos-bucket/sample/%')
                    ->orWhere('video_url', 'like', '%download.blender.org/%')
                    ->orWhere('video_url', 'like', '%ftp.nluug.nl/%')
                    ->orWhere('video_url', 'like', '%archive.org/download/%')
                    ->orWhere('video_url', 'like', '%bunny/movie.mp4%')
                    ->orWhere('video_url', 'like', '%bunny/trailer.mp4%');
            })
            ->get()
            ->each(function (Video $video) {
                $raw = $video->getAttributes()['video_url'] ?? null;
                $fixed = PlayableMediaUrl::normalize($raw);
                if ($fixed && $fixed !== $raw) {
                    $video->update(['video_url' => $fixed]);
                }
            });
    }
}
