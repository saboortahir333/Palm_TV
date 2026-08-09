import '../core/constants/api_endpoints.dart';

/// Live TV channel listing / playback DTO.
///
/// Matches Laravel `LiveChannel::toListingArray()` / `toPlaybackArray()`.
/// Listing rows never carry stream URLs; those arrive only on the detail
/// endpoint inside the playback descriptor.
class LiveChannelModel {
  final int id;
  final String name;
  final String slug;
  final String category;
  final String? logoPath;
  final String? streamUrl;
  final String? description;
  final String sourceType;
  final String? youtubeVideoId;
  final String? youtubeChannelId;
  final bool isActive;
  final bool isFeatured;
  final bool isPremium;
  final bool requiresSubscription;
  /// Now-playing title from manual EPG (`current_program.title`), if any.
  final String? currentProgram;

  const LiveChannelModel({
    required this.id,
    required this.name,
    required this.slug,
    required this.category,
    this.logoPath,
    this.streamUrl,
    this.description,
    this.sourceType = 'hls',
    this.youtubeVideoId,
    this.youtubeChannelId,
    required this.isActive,
    required this.isFeatured,
    this.isPremium = false,
    this.requiresSubscription = false,
    this.currentProgram,
  });

  bool get isYoutube => sourceType == 'youtube';
  bool get isHls => !isYoutube;

  factory LiveChannelModel.fromJson(Map<String, dynamic> json) {
    String? programTitle;
    final rawProgram = json['current_program'];
    if (rawProgram is Map) {
      programTitle = rawProgram['title']?.toString();
    }

    return LiveChannelModel(
      id: json['id'] != null ? int.tryParse(json['id'].toString()) ?? 0 : 0,
      name: json['name'] ?? '',
      slug: json['slug'] ?? '',
      category: json['category'] ?? '',
      logoPath: ApiEndpoints.buildImageUrl(json['logo_path']?.toString()),
      streamUrl: json['stream_url']?.toString(),
      description: json['description']?.toString(),
      sourceType: (json['source_type'] ?? 'hls').toString(),
      youtubeVideoId: json['youtube_video_id']?.toString(),
      youtubeChannelId: json['youtube_channel_id']?.toString(),
      isActive: json['is_active'] == 1 || json['is_active'] == true,
      isFeatured: json['is_featured'] == 1 || json['is_featured'] == true,
      isPremium: json['is_premium'] == 1 || json['is_premium'] == true,
      requiresSubscription: json['requires_subscription'] == 1 ||
          json['requires_subscription'] == true,
      currentProgram: programTitle,
    );
  }

  LiveChannelModel copyWith({
    String? streamUrl,
    String? youtubeVideoId,
    String? youtubeChannelId,
    String? sourceType,
    bool? requiresSubscription,
    bool? isPremium,
    String? currentProgram,
  }) {
    return LiveChannelModel(
      id: id,
      name: name,
      slug: slug,
      category: category,
      logoPath: logoPath,
      streamUrl: streamUrl ?? this.streamUrl,
      description: description,
      sourceType: sourceType ?? this.sourceType,
      youtubeVideoId: youtubeVideoId ?? this.youtubeVideoId,
      youtubeChannelId: youtubeChannelId ?? this.youtubeChannelId,
      isActive: isActive,
      isFeatured: isFeatured,
      isPremium: isPremium ?? this.isPremium,
      requiresSubscription:
          requiresSubscription ?? this.requiresSubscription,
      currentProgram: currentProgram ?? this.currentProgram,
    );
  }

  Map<String, dynamic> toListingJson() => {
        'id': id,
        'name': name,
        'slug': slug,
        'category': category,
        'logo_path': logoPath,
        'description': description,
        'source_type': sourceType,
        'is_active': isActive,
        'is_featured': isFeatured,
        'is_premium': isPremium,
        'requires_subscription': requiresSubscription,
        if (currentProgram != null)
          'current_program': {'title': currentProgram},
      };
}

/// Control-plane playback descriptor from `GET /v1/live/channels/{slug}`.
class LivePlaybackDescriptor {
  final String type;
  final bool isLive;
  final String? url;
  final List<String> fallbackUrls;
  final String? videoId;
  final String? channelId;
  final int? suggestedMaxHeight;

  const LivePlaybackDescriptor({
    required this.type,
    this.isLive = true,
    this.url,
    this.fallbackUrls = const [],
    this.videoId,
    this.channelId,
    this.suggestedMaxHeight,
  });

  bool get isYoutube => type == 'youtube';
  bool get isHls => type == 'hls';

  /// Primary + ordered backups for live HLS failover.
  List<String> get playableUrls {
    final urls = <String>[];
    if (url != null && url!.isNotEmpty) urls.add(url!);
    for (final f in fallbackUrls) {
      if (f.isNotEmpty && !urls.contains(f)) urls.add(f);
    }
    return urls;
  }

  factory LivePlaybackDescriptor.fromJson(Map<String, dynamic> json) {
    final rawFallbacks = json['fallback_urls'] as List? ?? [];
    return LivePlaybackDescriptor(
      type: (json['type'] ?? 'hls').toString(),
      isLive: json['is_live'] != false,
      url: json['url']?.toString(),
      fallbackUrls: rawFallbacks
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      videoId: json['video_id']?.toString(),
      channelId: json['channel_id']?.toString(),
      suggestedMaxHeight: json['suggested_max_height'] is int
          ? json['suggested_max_height'] as int
          : int.tryParse(json['suggested_max_height']?.toString() ?? ''),
    );
  }
}
