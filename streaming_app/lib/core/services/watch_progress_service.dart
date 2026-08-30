import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One locally cached watch position (Netflix-style continue watching).
class WatchProgressEntry {
  final int videoId;
  final int? episodeId;
  final int positionSeconds;
  final int? durationSeconds;
  final DateTime updatedAt;

  const WatchProgressEntry({
    required this.videoId,
    this.episodeId,
    required this.positionSeconds,
    this.durationSeconds,
    required this.updatedAt,
  });

  String get storageKey => WatchProgressService.keyFor(videoId, episodeId);

  double get progressFraction {
    if (positionSeconds <= 0) return 0;
    final duration = durationSeconds;
    if (duration != null && duration > 0) {
      return (positionSeconds / duration).clamp(0.0, 1.0);
    }
    // Soft estimate so thumbnails still show a bar before duration is known.
    return (positionSeconds / (positionSeconds + 600)).clamp(0.05, 0.9);
  }

  /// Meaningful mid-watch progress (show bar + resume dialog).
  bool get isResumable {
    if (positionSeconds < 15) return false;
    final fraction = progressFraction;
    if (fraction >= 0.95) return false;
    // Unknown duration but watched enough — still offer resume.
    if (durationSeconds == null || durationSeconds! <= 0) {
      return positionSeconds >= 15;
    }
    return fraction > 0 && fraction < 0.95;
  }

  Map<String, dynamic> toJson() => {
        'video_id': videoId,
        if (episodeId != null && episodeId! > 0) 'episode_id': episodeId,
        'position_seconds': positionSeconds,
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  factory WatchProgressEntry.fromJson(Map<String, dynamic> json) {
    return WatchProgressEntry(
      videoId: int.tryParse('${json['video_id']}') ?? 0,
      episodeId: () {
        final raw = json['episode_id'];
        if (raw == null) return null;
        final v = int.tryParse('$raw') ?? 0;
        return v > 0 ? v : null;
      }(),
      positionSeconds:
          int.tryParse('${json['position_seconds'] ?? 0}')?.clamp(0, 999999) ??
              0,
      durationSeconds: () {
        final raw = json['duration_seconds'] ?? json['duration'];
        if (raw == null) return null;
        return int.tryParse('$raw');
      }(),
      updatedAt: DateTime.tryParse('${json['updated_at'] ?? ''}')?.toLocal() ??
          DateTime.now(),
    );
  }

  WatchProgressEntry copyWith({
    int? positionSeconds,
    int? durationSeconds,
    DateTime? updatedAt,
  }) {
    return WatchProgressEntry(
      videoId: videoId,
      episodeId: episodeId,
      positionSeconds: positionSeconds ?? this.positionSeconds,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Persists watch positions in SharedPreferences so thumbnails + resume work
/// offline and for guests (API sync still happens when logged in).
class WatchProgressService {
  WatchProgressService._();
  static final WatchProgressService instance = WatchProgressService._();

  static const _prefsKey = 'palm_tv_watch_progress_v1';

  static String keyFor(int videoId, int? episodeId) {
    final ep = episodeId ?? 0;
    return ep > 0 ? '$videoId:$ep' : '$videoId';
  }

  Future<Map<String, WatchProgressEntry>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return {};

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, WatchProgressEntry>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        final item = WatchProgressEntry.fromJson(
          Map<String, dynamic>.from(value),
        );
        if (item.videoId <= 0) continue;
        out[item.storageKey] = item;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveAll(Map<String, WatchProgressEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    final map = <String, dynamic>{};
    for (final e in entries.entries) {
      map[e.key] = e.value.toJson();
    }
    await prefs.setString(_prefsKey, jsonEncode(map));
  }
}
