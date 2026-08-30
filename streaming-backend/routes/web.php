<?php

use App\Http\Controllers\PageController;
use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return view('welcome');
});

Route::controller(PageController::class)->group(function () {
    Route::get('/about', 'about')->name('about');
    Route::get('/terms', 'terms')->name('terms');
    Route::get('/terms-of-service', fn () => redirect()->route('terms', [], 301));
    Route::get('/privacy', 'privacy')->name('privacy');
    Route::get('/contact', 'contact')->name('contact');
    Route::get('/contact-us', fn () => redirect()->route('contact', [], 301));
    Route::get('/delete-account', 'deleteAccount')->name('delete-account');
});
