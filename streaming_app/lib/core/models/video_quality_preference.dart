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
  ///
  /// [maxHeightCap] is used for live recovery step-downs (and similar).
  /// Do **not** pass the API `suggested_max_height` here for explicit
  /// Profile qualities — use [initialLiveHeightCap] when starting playback.
  int effectiveTargetHeight({required bool isLive, int? maxHeightCap}) {
    final base = isLive ? targetHeightForLive : targetHeight;
    if (maxHeightCap == null || maxHeightCap <= 0) return base;
    return base < maxHeightCap ? base : maxHeightCap;
  }

  /// Height when opening Live (or applying Profile quality to Live).
  ///
  /// API `suggested_max_height` soft-caps **Auto only** (data-saver start).
  /// Explicit Profile picks (360p / 720p / 1080p) are honored as-is — matching
  /// VOD behavior. YouTube Live ignores this entirely (YouTube UI controls).
  int initialLiveHeightCap({int? suggestedMaxHeight}) {
    if (this != VideoQualityPreference.auto) {
      return targetHeight;
    }
    final base = targetHeightForLive;
    if (suggestedMaxHeight == null || suggestedMaxHeight <= 0) return base;
    return base < suggestedMaxHeight ? base : suggestedMaxHeight;
  }

  /// True when the user picked a fixed rung (not Auto) for Live/VOD.
  bool get isExplicitQuality => this != VideoQualityPreference.auto;

  /// Height cap for the server's live ABR ladder (null = uncapped ladder).
  ///
  /// This is a *ceiling*, not a pin: the player still adapts freely below it,
  /// which is what keeps live TV watchable on a weak connection. Low picks map
  /// to the 480p ladder because that is the smallest cap the backend publishes.
  int? get liveLadderCapHeight {
    switch (this) {
      case VideoQualityPreference.auto:
        return null;
      case VideoQualityPreference.p140:
      case VideoQualityPreference.p240:
      case VideoQualityPreference.p360:
      case VideoQualityPreference.p480:
        return 480;
      case VideoQualityPreference.p720:
        return 720;
      case VideoQualityPreference.p1080:
        return 1080;
    }
  }

  /// Soft floor when the network struggles — keeps 720/1080 watchable without
  /// crashing to 240p immediately. User's [targetHeight] is still the start cap.
  int liveRecoveryFloorHeight({Map<int, int>? serverFloors}) {
    if (serverFloors != null && serverFloors.containsKey(targetHeight)) {
      return serverFloors[targetHeight]!;
    }

    switch (this) {
      case VideoQualityPreference.p1080:
        return 480;
      case VideoQualityPreference.p720:
        return 360;
      case VideoQualityPreference.p480:
        return 240;
      case VideoQualityPreference.p360:
      case VideoQualityPreference.p240:
      case VideoQualityPreference.p140:
        return targetHeight;
      case VideoQualityPreference.auto:
        return 140;
    }
  }

  /// Next lower rung used when live playback stalls (null = already at floor).
  /// Returns null when [currentHeight] is at or below [liveRecoveryFloorHeight].
  VideoQualityPreference? nextLowerLiveStepFrom(int currentHeight) {
    final floor = liveRecoveryFloorHeight();
    if (currentHeight <= floor) return null;

    const ladder = [
      VideoQualityPreference.p1080,
      VideoQualityPreference.p720,
      VideoQualityPreference.p480,
      VideoQualityPreference.p360,
      VideoQualityPreference.p240,
      VideoQualityPreference.p140,
    ];
    for (final step in ladder) {
      if (step.targetHeight < currentHeight &&
          step.targetHeight >= floor) {
        return step;
      }
    }
    return null;
  }

  /// Next lower rung used when live playback stalls (null = already at floor).
  /// Prefer [nextLowerLiveStepFrom] when stepping from a dynamic cap.
  VideoQualityPreference? get nextLowerLiveStep {
    return nextLowerLiveStepFrom(targetHeightForLive);
  }

  /// Label shown in the Live quality sheet (Auto is data-saver oriented).
  String get liveLabel {
    if (this == VideoQualityPreference.auto) {
      return 'Auto (adapts for connection)';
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
