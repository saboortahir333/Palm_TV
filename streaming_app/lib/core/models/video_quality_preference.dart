/// User-selectable playback quality. Applied to VOD, downloads, and Live TV
/// (HLS) on this device. YouTube Live keeps YouTube's own quality controls.
enum VideoQualityPreference {
  auto,
  p140,
  p240,
  p360,
  p480,
  p720,
  p1080;

  String get label {
    switch (this) {
      case VideoQualityPreference.auto:
        return 'Auto';
      case VideoQualityPreference.p140:
        return '140p';
      case VideoQualityPreference.p240:
        return '240p';
      case VideoQualityPreference.p360:
        return '360p';
      case VideoQualityPreference.p480:
        return '480p';
      case VideoQualityPreference.p720:
        return '720p';
      case VideoQualityPreference.p1080:
        return '1080p';
    }
  }

  /// Target max height in pixels. [auto] uses the highest available ≤ 1080p.
  int get targetHeight {
    switch (this) {
      case VideoQualityPreference.auto:
        return 1080;
      case VideoQualityPreference.p140:
        return 140;
      case VideoQualityPreference.p240:
        return 240;
      case VideoQualityPreference.p360:
        return 360;
      case VideoQualityPreference.p480:
        return 480;
      case VideoQualityPreference.p720:
        return 720;
      case VideoQualityPreference.p1080:
        return 1080;
    }
  }

  /// Live Auto starts at 360p so weak networks can fill the buffer.
  /// Explicit picks (240p, 720p, …) keep their [targetHeight].
  int get targetHeightForLive {
    if (this == VideoQualityPreference.auto) return 360;
    return targetHeight;
  }

  /// Effective height cap for playback.
  int effectiveTargetHeight({required bool isLive, int? maxHeightCap}) {
    final base = isLive ? targetHeightForLive : targetHeight;
    if (maxHeightCap == null || maxHeightCap <= 0) return base;
    return base < maxHeightCap ? base : maxHeightCap;
  }

  /// Next lower rung used when live playback stalls (null = already at floor).
  VideoQualityPreference? get nextLowerLiveStep {
    const ladder = [
      VideoQualityPreference.p1080,
      VideoQualityPreference.p720,
      VideoQualityPreference.p480,
      VideoQualityPreference.p360,
      VideoQualityPreference.p240,
      VideoQualityPreference.p140,
    ];
    final h = targetHeightForLive;
    for (final step in ladder) {
      if (step.targetHeight < h) return step;
    }
    return null;
  }

  /// Label shown in the Live quality sheet (Auto is data-saver oriented).
  String get liveLabel {
    if (this == VideoQualityPreference.auto) {
      return 'Auto (starts at 360p)';
    }
    return label;
  }

  static const List<VideoQualityPreference> selectable = [
    VideoQualityPreference.auto,
    VideoQualityPreference.p140,
    VideoQualityPreference.p240,
    VideoQualityPreference.p360,
    VideoQualityPreference.p480,
    VideoQualityPreference.p720,
    VideoQualityPreference.p1080,
  ];

  static VideoQualityPreference fromStorage(String? raw) {
    if (raw == null || raw.isEmpty) return VideoQualityPreference.auto;
    return VideoQualityPreference.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => VideoQualityPreference.auto,
    );
  }

  /// Reverse of [targetHeight], for restoring the quality a download was
  /// originally started at.
  static VideoQualityPreference fromTargetHeight(int? height) {
    if (height == null) return VideoQualityPreference.auto;
    for (final quality in selectable) {
      if (quality != VideoQualityPreference.auto &&
          quality.targetHeight == height) {
        return quality;
      }
    }
    return VideoQualityPreference.auto;
  }

  /// Parse labels like "720p", "720", "1280x720".
  static int? heightFromResolutionLabel(String? label) {
    if (label == null || label.isEmpty) return null;
    final lower = label.trim().toLowerCase();
    if (lower == 'auto') return null;
    final dim = RegExp(r'(\d+)\s*[x×]\s*(\d+)').firstMatch(lower);
    if (dim != null) {
      return int.tryParse(dim.group(2)!);
    }
    final p = RegExp(r'(\d+)\s*p').firstMatch(lower);
    if (p != null) return int.tryParse(p.group(1)!);
    return int.tryParse(lower.replaceAll(RegExp(r'[^0-9]'), ''));
  }
}
