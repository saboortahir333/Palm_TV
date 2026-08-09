class PlayerState {
  final String videoUrl;
  final String? videoTitle;
  final String? selectedQuality;
  final int playbackPosition;
  final bool isFullscreen;
  final bool isPiPEnabled;

  PlayerState({
    required this.videoUrl,
    this.videoTitle,
    this.selectedQuality,
    this.playbackPosition = 0,
    this.isFullscreen = false,
    this.isPiPEnabled = false,
  });

  PlayerState copyWith({
    String? videoUrl,
    String? videoTitle,
    String? selectedQuality,
    int? playbackPosition,
    bool? isFullscreen,
    bool? isPiPEnabled,
  }) {
    return PlayerState(
      videoUrl: videoUrl ?? this.videoUrl,
      videoTitle: videoTitle ?? this.videoTitle,
      selectedQuality: selectedQuality ?? this.selectedQuality,
      playbackPosition: playbackPosition ?? this.playbackPosition,
      isFullscreen: isFullscreen ?? this.isFullscreen,
      isPiPEnabled: isPiPEnabled ?? this.isPiPEnabled,
    );
  }
}
