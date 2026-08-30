import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:palm_tv/core/models/video_quality_preference.dart';
import 'package:palm_tv/core/providers/subscription_provider.dart';

const _prefsKey = 'video_quality_preference';

final videoQualityProvider =
    StateNotifierProvider<VideoQualityNotifier, VideoQualityPreference>((ref) {
  return VideoQualityNotifier();
});

/// Preference after applying the active subscription height cap.
/// Use this for actual playback / downloads. Keep [videoQualityProvider] for
/// the raw user preference shown in Profile.
final effectiveVideoQualityProvider =
    Provider<VideoQualityPreference>((ref) {
  final pref = ref.watch(videoQualityProvider);
  final cap = ref.watch(subscriptionProvider.select((s) => s.maxHeightCap));
  if (pref == VideoQualityPreference.auto) return pref;
  if (pref.targetHeight <= cap) return pref;
  return VideoQualityPreference.fromTargetHeight(cap);
});

/// Subscription max height for HLS ladder / resolver caps (includes Auto).
final subscriptionMaxHeightCapProvider = Provider<int>((ref) {
  return ref.watch(subscriptionProvider.select((s) => s.maxHeightCap));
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
