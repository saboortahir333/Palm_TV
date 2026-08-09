<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Video;
use App\Models\LiveChannel;
use App\Models\Category;
use App\Models\Banner;
use App\Models\Favorite;
use App\Models\WatchHistory;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class MediaApiController extends Controller
{
    /**
     * High-performance payload serving the mobile app home screen components.
     * Bundles featured contents, categorical lists, and live TV streams.
     */
    public function getHomeFeed(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => [
                'featured_videos' => Video::where('is_active', true)
                    ->where('is_featured', true)
                    ->with('streams')
                    ->latest()
                    ->get(),

                'categories' => Category::with(['videos' => function ($query) {
                    $query->where('is_active', true)->with('streams')->latest();
                }])->get(),

                'live_channels' => LiveChannel::where('is_active', true)
                    ->orderBy('name', 'asc')
                    ->get()
            ]
        ], 200);
    }

    /**
     * Individual fallback check for standalone video playback metadata.
     */
    public function getVideoDetails(string|int $id): JsonResponse
    {
        $video = Video::with(['streams', 'episodes'])->find($id);

        if (!$video) {
            return response()->json([
                'success' => false, 
                'message' => 'Video asset not found'
            ], 404);
        }

        return response()->json([
            'success' => true, 
            'data' => $video
        ], 200);
    }

    public function getBanners(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => Banner::where('active', true)->get()
        ], 200);
    }

    public function getLiveChannels(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => LiveChannel::where('is_active', true)->orderBy('name', 'asc')->get()
        ], 200);
    }

    public function getCategoryVideos(string $slug): JsonResponse
    {
        $category = Category::where('name', 'like', "%$slug%")->first();
        if (!$category) {
            return response()->json(['success' => false, 'message' => 'Category not found'], 404);
        }

        $videos = Video::where('category_id', $category->id)->where('is_active', true)->with('streams')->latest()->get();
        return response()->json(['success' => true, 'data' => $videos], 200);
    }

    public function search(Request $request): JsonResponse
    {
        $query = $request->input('q', '');
        $videos = Video::where('title', 'like', "%$query%")->where('is_active', true)->with('streams')->get();
        return response()->json(['success' => true, 'data' => $videos], 200);
    }

    public function getFavorites(Request $request): JsonResponse
    {
        $favorites = Favorite::where('user_id', $request->user()->id)->get();
        return response()->json(['success' => true, 'data' => $favorites], 200);
    }

    public function toggleFavorite(Request $request): JsonResponse
    {
        $userId = $request->user()->id;
        $videoId = $request->input('video_id');
        $liveChannelId = $request->input('live_channel_id');

        if (!$videoId && !$liveChannelId) {
            return response()->json(['success' => false, 'message' => 'Must provide video_id or live_channel_id'], 400);
        }

        $query = Favorite::where('user_id', $userId);
        if ($videoId) {
            $query->where('video_id', $videoId);
        } else {
            $query->where('live_channel_id', $liveChannelId);
        }

        $favorite = $query->first();

        if ($favorite) {
            $favorite->delete();
            return response()->json(['success' => true, 'message' => 'Removed from favorites', 'is_favorite' => false], 200);
        } else {
            Favorite::create([
                'user_id' => $userId,
                'video_id' => $videoId,
                'live_channel_id' => $liveChannelId
            ]);
            return response()->json(['success' => true, 'message' => 'Added to favorites', 'is_favorite' => true], 200);
        }
    }

    public function getWatchHistory(Request $request): JsonResponse
    {
        $history = WatchHistory::where('user_id', $request->user()->id)->latest()->get();
        return response()->json(['success' => true, 'data' => $history], 200);
    }

    public function updateWatchHistory(Request $request): JsonResponse
    {
        $userId = $request->user()->id;
        $videoId = $request->input('video_id');
        $position = $request->input('position_seconds', 0);

        if (!$videoId) {
            return response()->json(['success' => false, 'message' => 'video_id is required'], 400);
        }

        $history = WatchHistory::updateOrCreate(
            ['user_id' => $userId, 'video_id' => $videoId],
            ['position_seconds' => $position, 'updated_at' => now()]
        );

        return response()->json(['success' => true, 'data' => $history], 200);
    }
}