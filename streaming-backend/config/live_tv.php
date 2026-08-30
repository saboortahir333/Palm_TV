<?php

return [
    /*
    |--------------------------------------------------------------------------
    | Live stream health thresholds
    |--------------------------------------------------------------------------
    |
    | Consecutive probe failures before a channel moves from healthy → degraded
    | and from degraded → offline (removed from public listings). Tunable so a
    | single CDN blip never empties the Home Live TV row.
    |
    */
    'fail_threshold_degraded' => (int) env('LIVE_TV_FAIL_THRESHOLD_DEGRADED', 2),
    'fail_threshold_offline' => (int) env('LIVE_TV_FAIL_THRESHOLD_OFFLINE', 5),

    /** HTTP timeout (seconds) for a single HLS / YouTube probe. */
    'probe_timeout_seconds' => (int) env('LIVE_TV_PROBE_TIMEOUT', 8),

    /**
     * Max age of the newest EXTINF segment (seconds) before an HLS live
     * playlist is treated as stale-but-200 (effectively dead).
     */
    'hls_segment_max_age_seconds' => (int) env('LIVE_TV_HLS_SEGMENT_MAX_AGE', 90),

    /**
     * Hints returned to the Flutter live player — buffer / stall tuning for
     * slow mobile networks while honoring 720p / 1080p Profile picks.
     */
    'playback_hints' => [
        'buffer_secs' => (int) env('LIVE_TV_BUFFER_SECS', 14),
        'stall_recovery_secs' => (int) env('LIVE_TV_STALL_RECOVERY_SECS', 22),
        'recovery_cooldown_secs' => (int) env('LIVE_TV_RECOVERY_COOLDOWN_SECS', 8),
        'recovery_floors' => [
            1080 => 480,
            720 => 360,
            480 => 240,
            360 => 240,
        ],
    ],

    /*
    |--------------------------------------------------------------------------
    | ABR manifest proxy
    |--------------------------------------------------------------------------
    |
    | Only master playlists pass through this server; segments stay on the
    | origin CDN. Masters are near-static, so they cache well.
    |
    */
    'manifest_timeout' => (int) env('LIVE_TV_MANIFEST_TIMEOUT', 8),
    'manifest_cache_seconds' => (int) env('LIVE_TV_MANIFEST_CACHE_SECONDS', 300),
    'manifest_link_ttl_minutes' => (int) env('LIVE_TV_MANIFEST_LINK_TTL', 360),
    'probe_user_agent' => env('LIVE_TV_PROBE_USER_AGENT', 'PalmTV/1.0'),

    /** Quality caps we publish signed ladder URLs for. */
    'manifest_caps' => [480, 720, 1080],

    /**
     * YouTube Data API v3 key — server-side only. Used to resolve the current
     * live broadcast from youtube_channel_id and to verify embeddability.
     * Never ship this key in the Flutter app.
     */
    'youtube_data_api_key' => env('YOUTUBE_DATA_API_KEY'),
];
