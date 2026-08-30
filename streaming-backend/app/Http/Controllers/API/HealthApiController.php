<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Redis;

/**
 * Gateway health probe for deploy verification (DB + Redis + cache driver).
 */
class HealthApiController extends Controller
{
    public function __invoke(): JsonResponse
    {
        $database = 'ok';
        $redis = 'ok';
        $errors = [];

        try {
            DB::connection()->getPdo();
            DB::select('select 1');
        } catch (\Throwable $e) {
            $database = 'fail';
            $errors['database'] = $e->getMessage();
        }

        try {
            Redis::connection('cache')->ping();
        } catch (\Throwable $e) {
            try {
                Redis::connection()->ping();
            } catch (\Throwable $e2) {
                $redis = config('cache.default') === 'redis' ? 'fail' : 'skipped';
                if ($redis === 'fail') {
                    $errors['redis'] = $e2->getMessage();
                }
            }
        }

        $ok = $database === 'ok' && ($redis === 'ok' || $redis === 'skipped');

        return response()->json([
            'success' => $ok,
            'data' => [
                'database' => $database,
                'redis' => $redis,
                'cache_store' => config('cache.default'),
                'gateway' => 'palm-v1',
            ],
            'errors' => $errors ?: null,
        ], $ok ? 200 : 503);
    }
}
