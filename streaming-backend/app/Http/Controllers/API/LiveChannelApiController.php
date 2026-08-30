<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Services\Gateway\HlsManifestProxy;
use App\Services\Gateway\LiveStreamingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;

/**
 * Live TV control plane HTTP adapter.
 * Domain logic lives in LiveStreamingService.
 */
class LiveChannelApiController extends Controller
{
    public function __construct(
        private readonly LiveStreamingService $live,
        private readonly HlsManifestProxy $manifests,
    ) {}

    /**
     * Capped master playlist for a channel (signed URL, consumed by the player).
     *
     * Returns the full variant ladder under `max_height` so the player can
     * adapt mid-stream instead of stalling on a single pinned rendition.
     */
    public function master(Request $request, string $slug): Response|JsonResponse
    {
        $requestedMax = (int) $request->query('max_height', 0);
        $user = auth('sanctum')->user();
        $entitlementMax = $user ? $user->playbackMaxHeight() : 480;
        $maxHeight = $requestedMax > 0
            ? min($requestedMax, $entitlementMax)
            : $entitlementMax;

        try {
            $channel = $this->live->resolveChannel($slug);
            if (! $channel) {
                return response()->json([
                    'success' => false,
                    'message' => 'Live channel not found.',
                ], 404);
            }

            $result = $this->manifests->master($channel, $maxHeight);

            if (($result['kind'] ?? null) === HlsManifestProxy::KIND_MANIFEST) {
                return response($result['body'], 200, [
                    'Content-Type' => 'application/vnd.apple.mpegurl',
                    'Cache-Control' => 'public, max-age=30',
                ]);
            }

            $upstream = (string) ($result['url'] ?? '');
            if ($upstream === '') {
                return response()->json([
                    'success' => false,
                    'message' => 'This live channel has no playable stream.',
                ], 404);
            }

            // Single-rendition upstream: nothing to cap, so let the device pull
            // it straight from the origin instead of relaying through us.
            return response('', 302, ['Location' => $upstream]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load this live stream right now.', $e, [
                'slug' => $slug,
                'max_height' => $maxHeight,
            ]);
        }
    }

    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'category' => ['nullable', 'string', 'max:255'],
        ]);

        $category = $validated['category'] ?? null;

        try {
            $payload = $this->live->listing($category);

            return response()->json([
                'success' => true,
                'data' => $payload,
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load live channels right now.', $e, [
                'category' => $category,
            ]);
        }
    }

    public function home(): JsonResponse
    {
        try {
            return response()->json([
                'success' => true,
                'data' => $this->live->home(),
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load live TV right now.', $e);
        }
    }

    public function show(Request $request, string $slug): JsonResponse
    {
        try {
            $user = auth('sanctum')->user();
            $payload = $this->live->show($slug, $user);

            if (! $payload) {
                return response()->json([
                    'success' => false,
                    'message' => 'Live channel not found.',
                ], 404);
            }

            return response()->json([
                'success' => true,
                'data' => $payload,
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load this live channel right now.', $e, [
                'slug' => $slug,
            ]);
        }
    }

    public function epg(Request $request, string $slug): JsonResponse
    {
        $validated = $request->validate([
            'date' => ['nullable', 'date'],
        ]);

        try {
            $date = $validated['date'] ?? now()->toDateString();
            $payload = $this->live->epg($slug, $date);

            if (! $payload) {
                return response()->json([
                    'success' => false,
                    'message' => 'Live channel not found.',
                ], 404);
            }

            return response()->json([
                'success' => true,
                'data' => $payload,
            ]);
        } catch (\Throwable $e) {
            return $this->failure('Unable to load EPG right now.', $e, [
                'slug' => $slug,
            ]);
        }
    }

    /**
     * @param  array<string, mixed>  $context
     */
    private function failure(string $message, \Throwable $e, array $context = []): JsonResponse
    {
        \Log::error('Live channel API failed', $context + [
            'error' => $e->getMessage(),
            'file' => $e->getFile(),
            'line' => $e->getLine(),
        ]);

        return response()->json([
            'success' => false,
            'message' => $message,
        ], 500);
    }
}
