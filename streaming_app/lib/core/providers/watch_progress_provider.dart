import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/watch_progress_service.dart';

final watchProgressProvider =
    StateNotifierProvider<WatchProgressNotifier, Map<String, WatchProgressEntry>>(
  (ref) => WatchProgressNotifier()..load(),
);

class WatchProgressNotifier
    extends StateNotifier<Map<String, WatchProgressEntry>> {
  WatchProgressNotifier() : super(const {});

  final WatchProgressService _service = WatchProgressService.instance;
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final data = await _service.loadAll();
    _loaded = true;
    if (!mounted) return;
    state = data;
  }

  WatchProgressEntry? entryFor(int videoId, {int? episodeId}) {
    return state[WatchProgressService.keyFor(videoId, episodeId)];
  }

  /// Best progress for a title card (movie, or any episode under a series id).
  WatchProgressEntry? bestForVideo(int videoId) {
    WatchProgressEntry? best;
    for (final entry in state.values) {
      if (entry.videoId != videoId) continue;
      if (!entry.isResumable) continue;
      if (best == null || entry.updatedAt.isAfter(best.updatedAt)) {
        best = entry;
      }
    }
    // Also surface near-complete / short watches for the bar when resumable
    // filter is too strict — prefer any mid-watch fraction for the bar.
    if (best != null) return best;

    for (final entry in state.values) {
      if (entry.videoId != videoId) continue;
      if (entry.positionSeconds < 5) continue;
      if (entry.progressFraction >= 0.95) continue;
      if (best == null || entry.updatedAt.isAfter(best.updatedAt)) {
        best = entry;
      }
    }
    return best;
  }

  double progressFractionFor(int videoId, {int? episodeId}) {
    final entry = episodeId != null && episodeId > 0
        ? entryFor(videoId, episodeId: episodeId)
        : bestForVideo(videoId);
    return entry?.progressFraction ?? 0;
  }

  Future<void> save({
    required int videoId,
    required int positionSeconds,
    int? episodeId,
    int? durationSeconds,
  }) async {
    if (videoId <= 0 || positionSeconds < 0) return;

    final key = WatchProgressService.keyFor(videoId, episodeId);
    final existing = state[key];

    // Near the end → clear (treat as finished, like Netflix).
    final duration = durationSeconds ?? existing?.durationSeconds;
    if (duration != null &&
        duration > 0 &&
        positionSeconds / duration >= 0.95) {
      await clear(videoId: videoId, episodeId: episodeId);
      return;
    }

    if (positionSeconds < 5) return;

    final next = WatchProgressEntry(
      videoId: videoId,
      episodeId: episodeId,
      positionSeconds: positionSeconds,
      durationSeconds: duration ?? existing?.durationSeconds,
      updatedAt: DateTime.now(),
    );

    final updated = Map<String, WatchProgressEntry>.from(state);
    updated[key] = next;
    state = updated;
    await _service.saveAll(updated);
  }

  Future<void> clear({required int videoId, int? episodeId}) async {
    final key = WatchProgressService.keyFor(videoId, episodeId);
    if (!state.containsKey(key)) return;
    final updated = Map<String, WatchProgressEntry>.from(state)..remove(key);
    state = updated;
    await _service.saveAll(updated);
  }

  /// Clear all episode/movie keys for a title (Start Over on series root).
  Future<void> clearVideo(int videoId) async {
    final updated = Map<String, WatchProgressEntry>.from(state)
      ..removeWhere((_, v) => v.videoId == videoId);
    if (updated.length == state.length) return;
    state = updated;
    await _service.saveAll(updated);
  }

  /// Merge server watch-history rows into local cache (logged-in users).
  Future<void> mergeFromServerHistory(List<dynamic> history) async {
    if (history.isEmpty) return;
    final updated = Map<String, WatchProgressEntry>.from(state);
    var changed = false;

    for (final raw in history) {
      if (raw is! Map) continue;
      final videoId = int.tryParse('${raw['video_id'] ?? raw['video']?['id']}') ??
          0;
      if (videoId <= 0) continue;
      final episodeId = () {
        final v = int.tryParse('${raw['episode_id'] ?? 0}') ?? 0;
        return v > 0 ? v : null;
      }();
      final position =
          int.tryParse('${raw['position_seconds'] ?? 0}')?.clamp(0, 999999) ?? 0;
      if (position < 5) continue;

      int? duration;
      final video = raw['video'];
      if (video is Map) {
        duration = int.tryParse('${video['duration'] ?? ''}');
      }

      final updatedAt =
          DateTime.tryParse('${raw['updated_at'] ?? ''}')?.toLocal() ??
              DateTime.now();

      final key = WatchProgressService.keyFor(videoId, episodeId);
      final local = updated[key];
      if (local != null && local.updatedAt.isAfter(updatedAt)) continue;

      updated[key] = WatchProgressEntry(
        videoId: videoId,
        episodeId: episodeId,
        positionSeconds: position,
        durationSeconds: duration ?? local?.durationSeconds,
        updatedAt: updatedAt,
      );
      changed = true;
    }

    if (!changed) return;
    state = updated;
    await _service.saveAll(updated);
  }
}
