class AppNotification {
  final String id;
  final String title;
  final String body;
  final String type;
  final DateTime createdAt;
  final bool isRead;
  final String? videoId;
  final String? channelId;
  final String? channelSlug;
  final String? imageUrl;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.isRead = false,
    this.videoId,
    this.channelId,
    this.channelSlug,
    this.imageUrl,
  });

  AppNotification copyWith({
    String? id,
    String? title,
    String? body,
    String? type,
    DateTime? createdAt,
    bool? isRead,
    String? videoId,
    String? channelId,
    String? channelSlug,
    String? imageUrl,
  }) {
    return AppNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
      videoId: videoId ?? this.videoId,
      channelId: channelId ?? this.channelId,
      channelSlug: channelSlug ?? this.channelSlug,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'type': type,
        'createdAt': createdAt.toIso8601String(),
        'isRead': isRead,
        'videoId': videoId,
        'channelId': channelId,
        'channelSlug': channelSlug,
        'imageUrl': imageUrl,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      type: json['type']?.toString() ?? 'system',
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      isRead: json['isRead'] == true,
      videoId: json['videoId']?.toString(),
      channelId: json['channelId']?.toString(),
      channelSlug: json['channelSlug']?.toString(),
      imageUrl: json['imageUrl']?.toString(),
    );
  }

  /// Icon category keys used by the UI.
  static const String typeNewContent = 'new_content';
  static const String typeSystem = 'system';
  static const String typePromo = 'promo';
  static const String typeLive = 'live';
  static const String typeDownload = 'download';
}
