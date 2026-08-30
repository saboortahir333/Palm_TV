<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\Response;

/**
 * Internal API gateway observability layer.
 * Auth and throttle stay on route middleware; this only tags responses.
 */
class ApiGatewayMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        $requestId = $request->headers->get('X-Request-Id') ?: (string) Str::uuid();
        $request->attributes->set('gateway_request_id', $requestId);

        /** @var Response $response */
        $response = $next($request);

        $response->headers->set('X-Request-Id', $requestId);
        $response->headers->set('X-Gateway', 'palm-v1');

        $cacheStatus = $request->attributes->get('gateway_cache', 'BYPASS');
        $response->headers->set('X-Cache', (string) $cacheStatus);

        return $response;
    }
}
