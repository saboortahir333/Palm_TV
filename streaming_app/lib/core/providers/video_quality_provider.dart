import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:palm_tv/core/models/video_quality_preference.dart';

const _prefsKey = 'video_quality_preference';

final videoQualityProvider =
    StateNotifierProvider<VideoQualityNotifier, VideoQualityPreference>((ref) {
  return VideoQualityNotifier();
});

class VideoQualityNotifier extends StateNotifier<VideoQualityPreference> {
  VideoQualityNotifier() : super(VideoQualityPreference.auto) {
    _loadFuture = _load();
  }

  late final Future<void> _loadFuture;

  /// Await before first playback so a saved preference is applied.
  Future<void> get ready => _loadFuture;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = VideoQualityPreference.fromStorage(prefs.getString(_prefsKey));
  }

  Future<void> setQuality(VideoQualityPreference quality) async {
    state = quality;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, quality.name);
  }
}
