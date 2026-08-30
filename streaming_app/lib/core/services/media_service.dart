import 'package:dio/dio.dart';
import '../network/api_client.dart';
import '../constants/api_endpoints.dart';
import '../../models/video_model.dart';
import '../../models/category_model.dart';
import '../../models/banner_model.dart';
import '../../models/live_channel_model.dart';

/// Paginated clips feed payload from `GET v1/media/clips`.
typedef ClipsFeedPage = ({
  List<VideoModel> videos,
  bool hasMore,
  int page,
  int perPage,
});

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

  /// Dedicated short-form clips feed (falls back to video_type=clip server-side).
  Future<ClipsFeedPage> getClips({int page = 1, int perPage = 30}) async {
    final response = await _client.dio.get(
      ApiEndpoints.clipsMedia,
      queryParameters: {'page': page, 'per_page': perPage},
    );
    _assertSuccess(response);
    final list = response.data['data'] as List? ?? [];
    final meta = response.data['meta'];
    final hasMore = parseClipsHasMore(meta);

    return (
      videos: list
          .map((v) => VideoModel.fromJson(v as Map<String, dynamic>))
          .toList(),
      hasMore: hasMore,
      page: page,
      perPage: perPage,
    );
  }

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

  /// Public for clips pagination tests and provider.
  static bool parseClipsHasMore(Object? meta) {
    if (meta is! Map) return false;
    final map = Map<String, dynamic>.from(meta);
    final raw = map['has_more'];
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final lower = raw.toLowerCase();
      return lower == 'true' || lower == '1';
    }
    return false;
  }

  void _assertSuccess(Response response) {
    if (response.data['success'] != true) {
      throw Exception(
        response.data['message'] ?? 'API returned success: false',
      );
    }
  }
}
