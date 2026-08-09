<?php

$shows = [
    ['title' => 'Breaking Bad', 'url' => 'https://static.tvmaze.com/uploads/images/original_untouched/501/1253519.jpg'],
    ['title' => 'Stranger Things Season 4', 'url' => 'https://static.tvmaze.com/uploads/images/original_untouched/595/1489169.jpg'],
    ['title' => 'The Crown Season 5', 'url' => 'https://static.tvmaze.com/uploads/images/original_untouched/480/1201097.jpg']
];

foreach ($shows as $show) {
    $video = App\Models\Video::where('title', 'like', '%' . explode(' ', $show['title'])[0] . '%')->first();
    if ($video) {
        $video->update([
            'is_featured' => 1,
            'is_active' => 1,
            'thumbnail_path' => $show['url']
        ]);
        echo "Updated " . $show['title'] . "\n";
    } else {
        App\Models\Video::create([
            'title' => $show['title'],
            'thumbnail_path' => $show['url'],
            'video_url' => 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
            'video_type' => 'vod',
            'is_active' => 1,
            'is_featured' => 1,
            'duration' => 3600
        ]);
        echo "Created " . $show['title'] . "\n";
    }
}
