<?php

/**
 * Clip / reel encoding targets for fast-start playback.
 *
 * Transcoding jobs feeding clip_play_url should meet these parameters so
 * client prefetch + ExoPlayer ABR can reach first frame quickly on weak links.
 */
return [
    /*
    |--------------------------------------------------------------------------
    | Pre-computed clips feed (cPanel: database cache + database queue)
    |--------------------------------------------------------------------------
    |
    | TTL: 3 hours — guest feed is refreshed every scheduler tick (5 min);
    | user feeds rotate via scheduler_batch_size. Bump TTL if clips publish rarely.
    */
    'feed' => [
        'ttl_seconds' => (int) env('CLIPS_FEED_TTL_SECONDS', 10_800),
        'max_ids' => (int) env('CLIPS_FEED_MAX_IDS', 500),
        'active_user_days' => (int) env('CLIPS_FEED_ACTIVE_DAYS', 7),
        'scheduler_batch_size' => (int) env('CLIPS_FEED_BATCH_SIZE', 20),
    ],

    'hls' => [
        'segment_duration_seconds' => 2,
        'keyframe_interval_seconds' => 2,
        'lowest_rung_height' => 360,
    ],
    'mp4' => [
        'faststart' => true, // moov atom at front of file
    ],
];
