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
     * YouTube Data API v3 key — server-side only. Used to resolve the current
     * live broadcast from youtube_channel_id and to verify embeddability.
     * Never ship this key in the Flutter app.
     */
    'youtube_data_api_key' => env('YOUTUBE_DATA_API_KEY'),
];
