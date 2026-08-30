<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Google Play package name
    |--------------------------------------------------------------------------
    */
    'package_name' => env('IAP_PACKAGE_NAME', 'com.spynigerianews.palmtv'),

    /*
    |--------------------------------------------------------------------------
    | Service account JSON for Google Play verification + RTDN sync
    |--------------------------------------------------------------------------
    */
    'service_account_path' => env(
        'GOOGLE_SERVICE_ACCOUNT_PATH',
        storage_path('app/private/google-service-account.json')
    ),

    /*
    |--------------------------------------------------------------------------
    | RTDN webhook URL (for Play Console / Pub/Sub push configuration)
    |--------------------------------------------------------------------------
    | MUST point at the Laravel API host — NOT the marketing site.
    */
    'rtdn_webhook_url' => env(
        'IAP_RTDN_WEBHOOK_URL',
        'https://admin.spynigerianews.com/api/v1/iap/rtdn'
    ),

];
