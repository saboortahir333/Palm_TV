import 'dart:convert';

enum DownloadStatus { pending, downloading, paused, completed, error }

class DownloadModel {
  final int videoId;
  final String title;
  final String? description;
  final String? thumbnailUrl;
  final int? duration;
  final String networkUrl;
  final String localPath;
  final DownloadStatus status;
  final double progress;

  /// Native background_downloader task id (for pause / resume / cancel).
  final String? taskId;

  /// Relative directory under application documents (e.g. downloads/uid_1).
  final String? directory;

  /// Filename only (e.g. palm_tv_vid_42.mp4).
  final String? filename;

  /// Video height this copy was fetched at, so a resume picks the same
  /// rendition the user asked for rather than re-deciding.
  final int? qualityHeight;

  DownloadModel({
    required this.videoId,
    required this.title,
    this.description,
    this.thumbnailUrl,
    this.duration,
    required this.networkUrl,
    required this.localPath,
    this.status = DownloadStatus.pending,
    this.progress = 0.0,
    this.taskId,
    this.directory,
    this.filename,
    this.qualityHeight,
  });

  DownloadModel copyWith({
    int? videoId,
    String? title,
    String? description,
    String? thumbnailUrl,
    int? duration,
    String? networkUrl,
    String? localPath,
    DownloadStatus? status,
    double? progress,
    String? taskId,
    String? directory,
    String? filename,
    int? qualityHeight,
  }) {
    return DownloadModel(
      videoId: videoId ?? this.videoId,
      title: title ?? this.title,
      description: description ?? this.description,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      duration: duration ?? this.duration,
      networkUrl: networkUrl ?? this.networkUrl,
      localPath: localPath ?? this.localPath,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      taskId: taskId ?? this.taskId,
      directory: directory ?? this.directory,
      filename: filename ?? this.filename,
      qualityHeight: qualityHeight ?? this.qualityHeight,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'videoId': videoId,
      'title': title,
      'description': description,
      'thumbnailUrl': thumbnailUrl,
      'duration': duration,
      'networkUrl': networkUrl,
      'localPath': localPath,
      'status': status.name,
      'progress': progress,
      'taskId': taskId,
      'directory': directory,
      'filename': filename,
      'qualityHeight': qualityHeight,
    };
  }

  factory DownloadModel.fromMap(Map<String, dynamic> map) {
    return DownloadModel(
      videoId: map['videoId']?.toInt() ?? 0,
      title: map['title'] ?? '',
      description: map['description'],
      thumbnailUrl: map['thumbnailUrl'],
      duration: map['duration']?.toInt(),
      networkUrl: map['networkUrl'] ?? '',
      localPath: map['localPath'] ?? '',
      status: DownloadStatus.values.firstWhere(
        (e) => e.name == (map['status'] ?? 'pending'),
        orElse: () => DownloadStatus.pending,
      ),
      progress: map['progress']?.toDouble() ?? 0.0,
      taskId: map['taskId'] as String?,
      directory: map['directory'] as String?,
      filename: map['filename'] as String?,
      qualityHeight: map['qualityHeight']?.toInt(),
    );
  }

  String toJson() => json.encode(toMap());

  factory DownloadModel.fromJson(String source) =>
      DownloadModel.fromMap(json.decode(source));
}
