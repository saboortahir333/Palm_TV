<?php

use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;
use App\Http\Controllers\API\MediaApiController;
use App\Http\Controllers\API\AuthController;
use App\Http\Controllers\API\LiveChannelApiController;
use App\Http\Controllers\API\AdsApiController;

/*
|--------------------------------------------------------------------------
| Protected User Routes (Requires Token Auth)
|--------------------------------------------------------------------------
*/
Route::middleware('auth:sanctum')->group(function () {
    Route::get('/v1/user', function (Request $request) {
        return $request->user()->makeHidden(['fcm_token']);
    });

    Route::post('/v1/auth/logout', [AuthController::class, 'logout']);

    Route::get('/v1/favorites', [MediaApiController::class, 'getFavorites']);
    Route::post('/v1/favorites', [MediaApiController::class, 'toggleFavorite'])
        ->middleware('throttle:60,1');

    Route::get('/v1/watch-history', [MediaApiController::class, 'getWatchHistory']);
    Route::post('/v1/watch-history', [MediaApiController::class, 'updateWatchHistory'])
        ->middleware('throttle:60,1');

    // Downloads registry — the offline library follows the account, the files
    // stay on the device.
    Route::get('/v1/downloads', [MediaApiController::class, 'getDownloads']);
    Route::post('/v1/downloads', [MediaApiController::class, 'registerDownload'])
        ->middleware('throttle:30,1');
    Route::delete('/v1/downloads/{videoId}', [MediaApiController::class, 'unregisterDownload'])
        ->whereNumber('videoId');

    Route::post('/v1/user/fcm-token', [AuthController::class, 'updateFcmToken'])
        ->middleware('throttle:20,1');

    // Event bus — authenticated + async job on the backend
    Route::post('/v1/events', [MediaApiController::class, 'recordPlaybackEvents'])
        ->middleware('throttle:120,1');
});

/*
|--------------------------------------------------------------------------
| Public Mobile App API Endpoints (V1)
|--------------------------------------------------------------------------
*/
Route::middleware('throttle:60,1')->prefix('v1')->group(function () {
    // Auth: tighter limits (Signup API hardening)
    Route::prefix('auth')->group(function () {
        Route::post('/register', [AuthController::class, 'register'])
            ->middleware('throttle:5,1');
        Route::post('/verify-email-otp', [AuthController::class, 'verifyEmailOtp'])
            ->middleware('throttle:10,1');
        Route::post('/resend-email-otp', [AuthController::class, 'resendEmailOtp'])
            ->middleware('throttle:5,1');
        Route::post('/login', [AuthController::class, 'login'])
            ->middleware('throttle:10,1');
        Route::post('/forgot-password', [AuthController::class, 'forgotPassword'])
            ->middleware('throttle:5,1');
        Route::post('/verify-reset-otp', [AuthController::class, 'verifyResetOtp'])
            ->middleware('throttle:10,1');
        Route::post('/reset-password', [AuthController::class, 'resetPassword'])
            ->middleware('throttle:5,1');
    });

    // Discovery + Play APIs
    Route::prefix('media')->group(function () {
        Route::get('/home', [MediaApiController::class, 'getHomeFeed']);
        Route::get('/video/{id}', [MediaApiController::class, 'getVideoDetails']);
        Route::get('/video/{id}/related', [MediaApiController::class, 'moreLikeThis']);
    });

    // Live TV: dual-source channels (HLS + official YouTube embeds)
    Route::prefix('live')->group(function () {
        Route::get('/home', [LiveChannelApiController::class, 'home']);
        Route::get('/channels', [LiveChannelApiController::class, 'index']);
        // Day guide must be registered before the generic {slug} show route.
        Route::get('/channels/{slug}/epg', [LiveChannelApiController::class, 'epg'])
            ->where('slug', '[A-Za-z0-9\\-_ %\.]+');
        // Allow URL-safe slugs; spaces are tolerated for legacy rows but
        // Filament should keep slugs as [a-z0-9-_]+ (see LiveChannelResource).
        Route::get('/channels/{slug}', [LiveChannelApiController::class, 'show'])
            ->where('slug', '[A-Za-z0-9\\-_ %\.]+');
    });

    Route::get('/banners', [MediaApiController::class, 'getBanners']);
    Route::get('/categories/{slug}', [MediaApiController::class, 'getCategoryVideos']);
    Route::get('/search', [MediaApiController::class, 'search']);

    // AdMob unit IDs + enable flags (public; no secrets beyond pub IDs)
    Route::get('/ads-config', [AdsApiController::class, 'config']);
});
