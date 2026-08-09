import 'video_model.dart';

class WatchHistoryItem {
  final int id;
  final int videoId;
  final int positionSeconds;
  final DateTime? updatedAt;
  final VideoModel? video;

  const WatchHistoryItem({
    required this.id,
    required this.videoId,
    required this.positionSeconds,
    this.updatedAt,
    this.video,
  });

  factory WatchHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawVideo = json['video'];
    Map<String, dynamic>? videoMap;
    if (rawVideo is Map) {
      videoMap = Map<String, dynamic>.from(rawVideo);
    }

    DateTime? updatedAt;
    final rawUpdated = json['updated_at'];
    if (rawUpdated != null) {
      updatedAt = DateTime.tryParse(rawUpdated.toString());
    }

    return WatchHistoryItem(
      id: int.tryParse('${json['id']}') ?? 0,
      videoId: int.tryParse('${json['video_id']}') ??
          int.tryParse('${videoMap?['id'] ?? ''}') ??
          0,
      positionSeconds:
          int.tryParse('${json['position_seconds'] ?? 0}')?.clamp(0, 999999) ??
              0,
      updatedAt: updatedAt,
      video: videoMap != null ? VideoModel.fromJson(videoMap) : null,
    );
  }

  double get progressFraction {
    final duration = video?.duration;
    if (duration == null || duration <= 0 || positionSeconds <= 0) {
      return 0;
    }
    return (positionSeconds / duration).clamp(0.0, 1.0);
  }

  String get progressLabel {
    final watched = _formatSeconds(positionSeconds);
    final duration = video?.duration;
    if (duration != null && duration > 0) {
      return '$watched / ${_formatSeconds(duration)}';
    }
    return 'Watched $watched';
  }

  String get relativeTimeLabel {
    final at = updatedAt?.toLocal();
    if (at == null) return 'Recently watched';

    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return 'Today';
  }

  static String _formatSeconds(int total) {
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}
