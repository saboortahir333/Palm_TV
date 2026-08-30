<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Jobs\ProcessPlaybackEventsJob;
use App\Services\Gateway\MovieCatalogService;
use App\Services\Gateway\SearchService;
use App\Services\Gateway\WatchlistService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * HTTP adapter for movie catalog, search, watchlist, and analytics routes.
 * Domain logic lives in App\Services\Gateway\*.
 */
class MediaApiController extends Controller
{
    public function __construct(
        private readonly MovieCatalogService $catalog,
        private readonly SearchService $search,
        private readonly WatchlistService $watchlist,
    ) {}

    public function getHomeFeed(): JsonResponse
    {
        $result = $this->catalog->homeFeed(auth('sanctum')->user());

        if (! ($result['success'] ?? false)) {
            return response()->json($result, 500);
        }

        return response()->json($result);
    }

    public function getVideoDetails(string|int $id): JsonResponse
    {
        $result = $this->catalog->videoDetails($id, auth('sanctum')->user());

        if (! ($result['success'] ?? false)) {
            return response()->json($result, 404);
        }

        return response()->json($result);
    }

    public function getBanners(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => $this->catalog->banners(),
        ]);
    }

    public function getCategoryVideos(string $slug, Request $request): JsonResponse
    {
        $page = max(1, (int) $request->input('page', 1));
        $perPage = min(50, max(1, (int) $request->input('per_page', 30)));
        $clipMode = in_array(strtolower(trim($slug)), ['clip', 'clips'], true);
        $payload = $this->catalog->categoryVideos(
            $slug,
            $page,
            $perPage,
            auth('sanctum')->user(),
            clipMode: $clipMode,
        );

        return response()->json([
            'success' => true,
            'data' => $payload['videos'],
            'meta' => $payload['meta'],
        ]);
    }

    public function getClips(Request $request): JsonResponse
    {
        $page = max(1, (int) $request->input('page', 1));
        $perPage = min(50, max(1, (int) $request->input('per_page', 30)));
        $payload = $this->catalog->clipsFeed(
            $page,
            $perPage,
            auth('sanctum')->user()
        );

        return response()->json([
            'success' => true,
            'data' => $payload['videos'],
            'meta' => $payload['meta'],
        ]);
    }

    public function search(Request $request): JsonResponse
    {
        $query = trim((string) $request->input('q', ''));
        $result = $this->search->search($query, auth('sanctum')->user());

        return response()->json([
            'success' => true,
            'data' => [
                'videos' => $result['videos'],
                'live_channels' => $result['live_channels'],
            ],
        ]);
    }

    public function getFavorites(Request $request): JsonResponse
    {
        return response()->json($this->watchlist->getFavorites($request));
    }

    public function toggleFavorite(Request $request): JsonResponse
    {
        $result = $this->watchlist->toggleFavorite($request);
        $status = (int) ($result['status'] ?? 200);
        unset($result['status']);

        return response()->json($result, $status);
    }

    public function getDownloads(Request $request): JsonResponse
    {
        return response()->json($this->watchlist->getDownloads($request));
    }

    public function registerDownload(Request $request): JsonResponse
    {
        $result = $this->watchlist->registerDownload($request);
        $status = (int) ($result['status'] ?? 200);
        unset($result['status']);

        return response()->json($result, $status);
    }

    public function unregisterDownload(Request $request, int $videoId): JsonResponse
    {
        return response()->json($this->watchlist->unregisterDownload($request, $videoId));
    }

    public function getWatchHistory(Request $request): JsonResponse
    {
        return response()->json($this->watchlist->getWatchHistory($request));
    }

    public function updateWatchHistory(Request $request): JsonResponse
    {
        $result = $this->watchlist->updateWatchHistory($request);
        $status = (int) ($result['status'] ?? 200);
        unset($result['status']);

        return response()->json($result, $status);
    }

    public function recordPlaybackEvents(Request $request): JsonResponse
    {
        $user = $request->user();
        $raw = $request->input('events');
        $batch = is_array($raw) ? $raw : [$request->all()];
        $events = array_values(array_filter(
            array_slice($batch, 0, 50),
            fn ($item) => is_array($item)
        ));

        ProcessPlaybackEventsJob::dispatchAfterResponse($user?->id, $events);

        return response()->json([
            'success' => true,
            'data' => [
                'queued' => count($events),
                'async' => true,
            ],
        ]);
    }

    public function moreLikeThis(string|int $id): JsonResponse
    {
        $result = $this->catalog->moreLikeThis($id, auth('sanctum')->user());

        if (! ($result['success'] ?? false)) {
            return response()->json($result, 404);
        }

        return response()->json($result);
    }
}
