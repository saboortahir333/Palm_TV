import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/media_service.dart';
import '../../../models/video_model.dart';
import 'clips_lru_cache.dart';
import 'clips_playback_telemetry.dart';

/// Resolves a direct playable URL for vertical clips/reels.
///
/// Feed rows must ship [clip_play_url] — the enrich API call is fallback-only.
class ClipsPlayback {
  const ClipsPlayback._();

  static final ClipsLruCache<int, String> _urlCache =
      ClipsLruCache<int, String>(maxSize: 50);
  static ClipsPlaybackTelemetry telemetry = ClipsPlaybackTelemetry();

  /// Retain cached URLs for clips still in the feed (LRU eviction, not full wipe).
  static void retainUrlsForFeed(Iterable<int> videoIds) {
    _urlCache.retainOnly(videoIds.toSet());
  }

  static bool isDirectlyPlayable(VideoModel video) {
    if (video.isYoutube) return true;
    final url = video.clipPlayUrl ?? '';
    return url.trim().isNotEmpty;
  }

  static Future<VideoModel> enrichIfNeeded(
    VideoModel video,
    MediaService media,
  ) async {
    if (video.isYoutube || isDirectlyPlayable(video)) return video;
    try {
      return await media.getVideoDetails(video.id);
    } catch (_) {
      return video;
    }
  }

  /// Resolve URL from feed inline fields first; API enrich is fallback-only.
  static Future<String?> resolveUrl(
    VideoModel video,
    MediaService media,
  ) async {
    if (video.isYoutube) return null;

    final cached = _urlCache.get(video.id);
    if (cached != null && cached.isNotEmpty) return cached;

    final fromFeed = directPlayUrl(video);
    if (fromFeed != null && fromFeed.isNotEmpty) {
      _urlCache.put(video.id, fromFeed);
      return fromFeed;
    }

    // Fallback path — should approach zero when feed ships clip_play_url.
    telemetry.markEnrichFallback(video.id);
    final enriched = await enrichIfNeeded(video, media);
    final url = directPlayUrl(enriched);
    if (url != null && url.isNotEmpty) {
      _urlCache.put(video.id, url);
    }
    return url;
  }

  static String? directPlayUrl(VideoModel video) {
    if (video.isYoutube) return null;
    final raw = video.clipPlayUrl?.trim() ?? '';
    if (raw.isEmpty) return null;
    final normalized = ApiEndpoints.buildMediaUrl(raw);
    return normalized.isEmpty ? raw : normalized;
  }
}
