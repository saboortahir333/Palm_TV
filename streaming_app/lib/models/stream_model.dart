import '../core/constants/api_endpoints.dart';

class StreamModel {
  final int id;
  final int videoId;
  final String url;
  final String resolution;
  final int priority;

  StreamModel({
    required this.id,
    required this.videoId,
    required this.url,
    required this.resolution,
    required this.priority,
  });

  factory StreamModel.fromJson(Map<String, dynamic> json) {
    return StreamModel(
      id: json['id'] != null ? int.tryParse(json['id'].toString()) ?? 0 : 0,
      videoId: json['video_id'] != null ? int.tryParse(json['video_id'].toString()) ?? 0 : 0,
      url: ApiEndpoints.buildMediaUrl(
        json['url'] ?? json['stream_url'] ?? '',
      ),
      resolution: json['resolution'] ?? 'Auto',
      priority: json['priority'] != null ? int.tryParse(json['priority'].toString()) ?? 1 : 1,
    );
  }
}
