import 'stream_model.dart';
import 'episode_model.dart';
import '../core/constants/api_endpoints.dart';

class VideoModel {
  final int id;
  final int? categoryId;
  final String title;
  final String description;
  final String? thumbnailPath;
  final String videoType;
  /// Streaming URL (may be HLS for smooth online playback).
  final String videoUrl;
  /// Best source for offline download (real progressive file or HLS pack URL).
  final String downloadUrl;
  final int? duration;
  final bool isFeatured;
  final bool isActive;
  /// ISO-ish region code from API (e.g. IN).
  final String? contentRegion;
  /// Language code from API (e.g. hi).
  final String? contentLanguage;
  final List<StreamModel> streams;
  final List<EpisodeModel> episodes;

  VideoModel({
    required this.id,
    this.categoryId,
    required this.title,
    required this.description,
    this.thumbnailPath,
    required this.videoType,
    required this.videoUrl,
    String? downloadUrl,
    this.duration,
    required this.isFeatured,
    required this.isActive,
    this.contentRegion,
    this.contentLanguage,
    required this.streams,
    this.episodes = const [],
  }) : downloadUrl = downloadUrl ?? videoUrl;

  bool get isSeries => videoType.toLowerCase() == 'series';

  bool get isIndianContent {
    final region = (contentRegion ?? '').trim().toUpperCase();
    return region == 'IN' || region == 'IND';
  }

  /// Official YouTube video id when [videoUrl] points at YouTube.
  String? get youtubeVideoId => extractYoutubeVideoId(videoUrl);

  bool get isYoutube => youtubeVideoId != null && youtubeVideoId!.isNotEmpty;

  /// True when the title can start playback in-app (root URL, YouTube, or episode).
  bool get hasInAppPlayback {
    if (isYoutube) return true;
    if (videoUrl.trim().isNotEmpty) return true;
    if (streams.any((s) => s.url.trim().isNotEmpty)) return true;
    return episodes.any(
      (e) =>
          extractYoutubeVideoId(e.videoUrl) != null ||
          e.videoUrl.trim().isNotEmpty,
    );
  }

  bool get isClip =>
      videoType.toLowerCase() == 'clip' || videoType.toLowerCase() == 'clips';

  /// Best URL for inline clip playback (feed clip_play_url, root, streams, episodes).
  String? get clipPlayUrl {
    if (isYoutube) return videoUrl;
    if (videoUrl.trim().isNotEmpty) return videoUrl;
    for (final stream in streams) {
      if (stream.url.trim().isNotEmpty) return stream.url;
    }
    for (final episode in episodes) {
      if (episode.videoUrl.trim().isNotEmpty) return episode.videoUrl;
    }
    return null;
  }

  /// API may expose [clip_play_url] on dedicated clips feed rows.
  static String? clipPlayUrlFromJson(Map<String, dynamic> json) {
    final dedicated = (json['clip_play_url'] ?? '').toString().trim();
    if (dedicated.isNotEmpty) return ApiEndpoints.buildMediaUrl(dedicated);
    final playable = (json['playable_url'] ?? json['video_url'] ?? '').toString();
    if (playable.isEmpty) return null;
    return ApiEndpoints.buildMediaUrl(playable);
  }

  static String? extractYoutubeVideoId(String? raw) {
    if (raw == null) return null;
    final input = raw.trim();
    if (input.isEmpty) return null;

    final uri = Uri.tryParse(input);
    if (uri != null) {
      if (uri.host.contains('youtu.be')) {
        final id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
        if (_isYoutubeId(id)) return id;
      }
      if (uri.host.contains('youtube.com') ||
          uri.host.contains('youtube-nocookie.com')) {
        final v = uri.queryParameters['v'];
        if (_isYoutubeId(v)) return v;
        final parts = uri.pathSegments;
        final embedIdx = parts.indexOf('embed');
        if (embedIdx >= 0 && embedIdx + 1 < parts.length) {
          final id = parts[embedIdx + 1];
          if (_isYoutubeId(id)) return id;
        }
        final shortsIdx = parts.indexOf('shorts');
        if (shortsIdx >= 0 && shortsIdx + 1 < parts.length) {
          final id = parts[shortsIdx + 1];
          if (_isYoutubeId(id)) return id;
        }
      }
      if (uri.scheme == 'youtube' && uri.host.isNotEmpty) {
        if (_isYoutubeId(uri.host)) return uri.host;
      }
    }

    if (input.toLowerCase().startsWith('youtube:')) {
      final id = input.substring('youtube:'.length).trim();
      if (_isYoutubeId(id)) return id;
    }

    if (_isYoutubeId(input)) return input;
    return null;
  }

  static bool _isYoutubeId(String? id) {
    if (id == null) return false;
    return RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id);
  }

  factory VideoModel.fromJson(Map<String, dynamic> json) {
    var streamList = json['streams'] as List? ?? [];
    List<StreamModel> parsedStreams =
        streamList.map((s) => StreamModel.fromJson(s)).toList();

    var episodeList = json['episodes'] as List? ?? [];
    List<EpisodeModel> parsedEpisodes =
        episodeList.map((e) => EpisodeModel.fromJson(e)).toList();

    final rawVideoUrl = (json['video_url'] ?? '').toString();
    final clipDedicated = clipPlayUrlFromJson(json);
    final playableUrl = clipDedicated ??
        (json['playable_url'] ?? rawVideoUrl).toString();
    final streamUrl = clipDedicated ?? ApiEndpoints.buildMediaUrl(playableUrl);
    final streamUrls = parsedStreams.map((s) => s.url).toList();

    return VideoModel(
      id: json['id'] != null ? int.tryParse(json['id'].toString()) ?? 0 : 0,
      categoryId: json['category_id'] != null
          ? int.tryParse(json['category_id'].toString())
          : null,
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      thumbnailPath: ApiEndpoints.buildImageUrl(json['thumbnail_path']),
      videoType: json['video_type'] ?? 'vod',
      videoUrl: streamUrl,
      downloadUrl: ApiEndpoints.resolveOfflineDownloadUrl(
            rawVideoUrl.isNotEmpty ? rawVideoUrl : streamUrl,
            alternateUrls: [
              streamUrl,
              ...streamUrls,
              if ((json['download_url'] ?? '').toString().isNotEmpty)
                (json['download_url']).toString(),
            ],
          ) ??
          streamUrl,
      duration: json['duration'] != null
          ? int.tryParse(json['duration'].toString())
          : null,
      isFeatured: (json['is_featured'] == 1 || json['is_featured'] == true),
      isActive: (json['is_active'] == 1 || json['is_active'] == true),
      contentRegion: json['content_region']?.toString(),
      contentLanguage: json['content_language']?.toString(),
      streams: parsedStreams,
      episodes: parsedEpisodes,
    );
  }
}
