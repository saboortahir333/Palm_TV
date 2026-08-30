<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Schedule::command('app:notify-expiring-subscriptions')->dailyAt('10:00');
Schedule::command('app:notify-live-event')->everyFifteenMinutes();

// Live TV reliability: HLS freshness + YouTube broadcast resolution
Schedule::command('streams:check')->everyThirtyMinutes();

// Netflix-style discovery: recompute trending from playback events (Spark substitute)
Schedule::command('palm:recompute-trending')->hourly();

// Prune stale continue-watching rows (avoid DELETE on every API hit)
Schedule::command('palm:prune-watch-history')->dailyAt('03:15');

// Clips/reels: queue batched feed precompute (guest + N active users per tick)
Schedule::command('palm:precompute-clips-feeds')
    ->everyFiveMinutes()
    ->withoutOverlapping(8);

// Run database backup daily at 2 AM
Schedule::command('backup:run')->dailyAt('02:00');
