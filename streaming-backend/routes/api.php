<?php

use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;
use App\Http\Controllers\API\MediaApiController;
use App\Http\Controllers\API\AuthController;
use App\Http\Controllers\API\LiveChannelApiController;
use App\Http\Controllers\API\AdsApiController;
use App\Http\Controllers\API\HealthApiController;
use App\Http\Controllers\API\IapController;

/*
|--------------------------------------------------------------------------
| Palm TV Internal API Gateway (v1)
|--------------------------------------------------------------------------
| Same public paths as before — Flutter clients need no URL changes.
| Groups map to domain services: Auth, Movie, Search, Watchlist,
| Streaming/Live, Analytics, Ads.
*/

/*
|--------------------------------------------------------------------------
| Health (gateway probe)
|--------------------------------------------------------------------------
*/
Route::get('/v1/health', HealthApiController::class)
    ->middleware('throttle:60,1');

/*
|--------------------------------------------------------------------------
| Auth + Watchlist + Analytics (Requires Token Auth)
|--------------------------------------------------------------------------
*/
Route::middleware('auth:sanctum')->group(function () {
    // Auth service — Flutter expects { success, data }
    Route::get('/v1/user', function (Request $request) {
        $user = $request->user();
        $user->loadMissing('subscription');

        return response()->json([
            'success' => true,
            'data' => $user->toApiArray(),
        ]);
    });
    Route::post('/v1/auth/logout', [AuthController::class, 'logout']);
    Route::post('/v1/user/fcm-token', [AuthController::class, 'updateFcmToken'])
        ->middleware('throttle:20,1');

    // Google Play Billing / IAP
    Route::get('/v1/iap/status', [IapController::class, 'status']);
    Route::post('/v1/iap/verify', [IapController::class, 'verify'])
        ->middleware('throttle:30,1');
    Route::post('/v1/iap/restore', [IapController::class, 'restore'])
        ->middleware('throttle:20,1');

    // Watchlist service
    Route::get('/v1/favorites', [MediaApiController::class, 'getFavorites']);
    Route::post('/v1/favorites', [MediaApiController::class, 'toggleFavorite'])
        ->middleware('throttle:60,1');
    Route::get('/v1/watch-history', [MediaApiController::class, 'getWatchHistory']);
    Route::post('/v1/watch-history', [MediaApiController::class, 'updateWatchHistory'])
        ->middleware('throttle:60,1');
    Route::get('/v1/downloads', [MediaApiController::class, 'getDownloads']);
    Route::post('/v1/downloads', [MediaApiController::class, 'registerDownload'])
        ->middleware('throttle:30,1');
    Route::delete('/v1/downloads/{videoId}', [MediaApiController::class, 'unregisterDownload'])
        ->whereNumber('videoId');

    // Analytics service
    Route::post('/v1/events', [MediaApiController::class, 'recordPlaybackEvents'])
        ->middleware('throttle:120,1');
});

/*
|--------------------------------------------------------------------------
| Public discovery + auth endpoints
|--------------------------------------------------------------------------
*/
Route::middleware('throttle:60,1')->prefix('v1')->group(function () {
    // Auth service (public)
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

    // Movie / Catalog service
    Route::prefix('media')->group(function () {
        Route::get('/home', [MediaApiController::class, 'getHomeFeed']);
        Route::get('/clips', [MediaApiController::class, 'getClips']);
        Route::get('/video/{id}', [MediaApiController::class, 'getVideoDetails']);
        Route::get('/video/{id}/related', [MediaApiController::class, 'moreLikeThis']);
    });
    Route::get('/banners', [MediaApiController::class, 'getBanners']);
    Route::get('/categories/{slug}', [MediaApiController::class, 'getCategoryVideos']);

    // Search service
    Route::get('/search', [MediaApiController::class, 'search']);

    // Streaming / Live service
    Route::prefix('live')->group(function () {
        Route::get('/home', [LiveChannelApiController::class, 'home']);
        Route::get('/channels', [LiveChannelApiController::class, 'index']);
        Route::get('/channels/{slug}/epg', [LiveChannelApiController::class, 'epg'])
            ->where('slug', '[A-Za-z0-9\\-_ %\.]+');
        Route::get('/channels/{slug}', [LiveChannelApiController::class, 'show'])
            ->where('slug', '[A-Za-z0-9\\-_ %\.]+');
    });

    // Fetched by the player itself, so it carries a signature instead of a
    // bearer token. Keeps premium ladders from being publicly guessable.
    Route::get('/live/manifest/{slug}/master.m3u8', [LiveChannelApiController::class, 'master'])
        ->middleware('signed')
        ->name('live.manifest')
        ->where('slug', '[A-Za-z0-9\\-_ %\.]+');

    // Ads service
    Route::get('/ads-config', [AdsApiController::class, 'config']);

    // Subscription catalog (public — prices for UI; Play Store is source of truth)
    Route::get('/iap/plans', [IapController::class, 'plans']);

    // Google Play RTDN (Pub/Sub push — public, no Sanctum)
    Route::post('/iap/rtdn', [IapController::class, 'rtdn']);
});
