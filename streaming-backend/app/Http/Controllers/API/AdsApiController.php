<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Services\Gateway\AdsConfigService;
use Illuminate\Http\JsonResponse;

class AdsApiController extends Controller
{
    public function __construct(
        private readonly AdsConfigService $ads,
    ) {}

    /**
     * Public ads config for the mobile app.
     * GET /api/v1/ads-config
     */
    public function config(): JsonResponse
    {
        return response()->json([
            'status' => 'success',
            'data' => $this->ads->config(),
        ]);
    }
}
