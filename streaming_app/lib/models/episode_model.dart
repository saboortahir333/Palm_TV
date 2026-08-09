import '../core/constants/api_endpoints.dart';

class EpisodeModel {
  final int id;
  final int videoId;
  final int seasonNumber;
  final int episodeNumber;
  final String title;
  final String? description;
  final String videoUrl;
  final String downloadUrl;
  final String? thumbnailUrl;
  final int? duration; // duration in seconds

  EpisodeModel({
    required this.id,
    required this.videoId,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.title,
    this.description,
    required this.videoUrl,
    String? downloadUrl,
    this.thumbnailUrl,
    this.duration,
  }) : downloadUrl = downloadUrl ?? videoUrl;

  factory EpisodeModel.fromJson(Map<String, dynamic> json) {
    final rawVideoUrl = (json['video_url'] ?? '').toString();
    final playableUrl = (json['playable_url'] ?? rawVideoUrl).toString();
    final streamUrl = ApiEndpoints.buildMediaUrl(playableUrl);

    return EpisodeModel(
      id: json['id'] != null ? int.tryParse(json['id'].toString()) ?? 0 : 0,
      videoId:
          json['video_id'] != null ? int.tryParse(json['video_id'].toString()) ?? 0 : 0,
      seasonNumber: json['season_number'] != null
          ? int.tryParse(json['season_number'].toString()) ?? 1
          : 1,
      episodeNumber: json['episode_number'] != null
          ? int.tryParse(json['episode_number'].toString()) ?? 1
          : 1,
      title: json['title'] ?? 'Unknown Episode',
      description: json['description'],
      videoUrl: streamUrl,
      downloadUrl: ApiEndpoints.resolveOfflineDownloadUrl(
            rawVideoUrl.isNotEmpty ? rawVideoUrl : streamUrl,
            alternateUrls: [
              streamUrl,
              if ((json['download_url'] ?? '').toString().isNotEmpty)
                (json['download_url']).toString(),
            ],
          ) ??
          streamUrl,
      thumbnailUrl: ApiEndpoints.buildImageUrl(
        json['thumbnail_url'] ?? json['thumbnail_path'],
      ),
      duration: json['duration'] != null
          ? int.tryParse(json['duration'].toString())
          : null,
    );
  }
}
