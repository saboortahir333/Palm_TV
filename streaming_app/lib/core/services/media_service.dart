import 'package:dio/dio.dart';
import '../network/api_client.dart';
import '../constants/api_endpoints.dart';
import '../../models/video_model.dart';
import '../../models/category_model.dart';
import '../../models/banner_model.dart';
import '../../models/live_channel_model.dart';

/// Handles all media-related API calls:
/// home feed, categories, video details, search, and banners.
class MediaService {
  final ApiClient _client;
  MediaService(this._client);

  // ── Home Feed ──────────────────────────────────────────────────────────────

  /// Returns featured videos and categories for the home feed.
  Future<Map<String, dynamic>> getHomeFeed() async {
    final response = await _client.dio.get(ApiEndpoints.homeMedia);
    _assertSuccess(response);
    return response.data['data'] as Map<String, dynamic>;
  }

  /// Parses the home feed into typed lists (VOD + optional Live TV row).
  Future<
      ({
        List<VideoModel> featuredVideos,
        List<CategoryModel> categories,
        List<LiveChannelModel> liveChannels,
      })> getHomeFeedParsed() async {
    final data = await getHomeFeed();

    final featuredVideos = (data['featured_videos'] as List? ?? [])
        .map((v) => VideoModel.fromJson(v as Map<String, dynamic>))
        .toList();

    final categories = (data['categories'] as List? ?? [])
        .map((c) => CategoryModel.fromJson(c as Map<String, dynamic>))
        .toList();

    // Live outage must never break the VOD home feed — empty list is fine.
    final liveChannels = (data['live_channels'] as List? ?? [])
        .map((c) => LiveChannelModel.fromJson(c as Map<String, dynamic>))
        .toList();

    return (
      featuredVideos: featuredVideos,
      categories: categories,
      liveChannels: liveChannels,
    );
  }

  // ── Banners ────────────────────────────────────────────────────────────────

  Future<List<BannerModel>> getBanners() async {
    final response = await _client.dio.get(ApiEndpoints.banners);
    _assertSuccess(response);
    final list = response.data['data'] as List? ?? [];
    return list
        .map((b) => BannerModel.fromJson(b as Map<String, dynamic>))
        .toList();
  }

  // ── Category Videos ────────────────────────────────────────────────────────

  /// Fetches videos for a category using the LIKE-based backend query.
  /// e.g. getCategoryVideos('movies') matches "Trending Movies", "Funny Movies"
  Future<List<VideoModel>> getCategoryVideos(String slug) async {
    final response = await _client.dio.get('v1/categories/$slug');
    _assertSuccess(response);
    final list = response.data['data'] as List? ?? [];
    return list
        .map((v) => VideoModel.fromJson(v as Map<String, dynamic>))
        .toList();
  }

  // ── Single Video ───────────────────────────────────────────────────────────

  Future<VideoModel> getVideoDetails(int id) async {
    final response = await _client.dio.get('v1/media/video/$id');
    _assertSuccess(response);
    return VideoModel.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  // ── Search ─────────────────────────────────────────────────────────────────

  /// Videos + live channels. Shape matches Laravel Phase 4 search payload.
  Future<({List<VideoModel> videos, List<LiveChannelModel> liveChannels})>
      search(String query) async {
    final response = await _client.dio.get(
      ApiEndpoints.search,
      queryParameters: {'q': query},
    );
    _assertSuccess(response);
    final raw = response.data['data'];

    // Backward-compatible: older servers returned a bare video list.
    if (raw is List) {
      return (
        videos: raw
            .map((v) => VideoModel.fromJson(v as Map<String, dynamic>))
            .toList(),
        liveChannels: const <LiveChannelModel>[],
      );
    }

    final map = raw is Map<String, dynamic>
        ? raw
        : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});

    final videos = (map['videos'] as List? ?? [])
        .map((v) => VideoModel.fromJson(v as Map<String, dynamic>))
        .toList();
    final liveChannels = (map['live_channels'] as List? ?? [])
        .map((c) => LiveChannelModel.fromJson(c as Map<String, dynamic>))
        .toList();

    return (videos: videos, liveChannels: liveChannels);
  }

  // ── Watch History ──────────────────────────────────────────────────────────

  Future<void> saveWatchPosition({
    required int videoId,
    required int positionSeconds,
    int? episodeId,
  }) async {
    final data = <String, dynamic>{
      'video_id': videoId,
      'position_seconds': positionSeconds,
    };
    if (episodeId != null && episodeId > 0) {
      data['episode_id'] = episodeId;
    }
    await _client.dio.post(ApiEndpoints.watchHistory, data: data);
  }

  Future<List<Map<String, dynamic>>> getWatchHistory() async {
    final response = await _client.dio.get(ApiEndpoints.watchHistory);
    _assertSuccess(response);
    return (response.data['data'] as List? ?? []).cast<Map<String, dynamic>>();
  }

  // ── Favorites ──────────────────────────────────────────────────────────────

  Future<void> toggleFavorite({int? videoId, int? liveChannelId}) async {
    final body = <String, dynamic>{};
    if (videoId != null) body['video_id'] = videoId;
    if (liveChannelId != null) body['live_channel_id'] = liveChannelId;
    await _client.dio.post(ApiEndpoints.favorites, data: body);
  }

  // ── Private Helpers ────────────────────────────────────────────────────────

  void _assertSuccess(Response response) {
    if (response.data['success'] != true) {
      throw Exception(
        response.data['message'] ?? 'API returned success: false',
      );
    }
  }
}
