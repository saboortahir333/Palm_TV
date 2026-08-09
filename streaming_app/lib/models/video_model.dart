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
    required this.streams,
    this.episodes = const [],
  }) : downloadUrl = downloadUrl ?? videoUrl;

  factory VideoModel.fromJson(Map<String, dynamic> json) {
    var streamList = json['streams'] as List? ?? [];
    List<StreamModel> parsedStreams =
        streamList.map((s) => StreamModel.fromJson(s)).toList();

    var episodeList = json['episodes'] as List? ?? [];
    List<EpisodeModel> parsedEpisodes =
        episodeList.map((e) => EpisodeModel.fromJson(e)).toList();

    final rawVideoUrl = (json['video_url'] ?? '').toString();
    final playableUrl = (json['playable_url'] ?? rawVideoUrl).toString();
    final streamUrl = ApiEndpoints.buildMediaUrl(playableUrl);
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
      streams: parsedStreams,
      episodes: parsedEpisodes,
    );
  }
}
