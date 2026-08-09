<?php

use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return view('welcome');
});

/** Public privacy policy for Google Play / store listings */
Route::get('/privacy', function () {
    return view('privacy');
})->name('privacy');

/** Account deletion instructions for Google Play Data safety */
Route::get('/delete-account', function () {
    return view('delete-account');
})->name('delete-account');
