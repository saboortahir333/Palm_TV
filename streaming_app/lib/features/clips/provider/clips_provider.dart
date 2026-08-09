import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/video_model.dart';
import '../../home/provider/home_feed_provider.dart';

class ClipsState {
  final bool isLoading;
  final List<VideoModel> clips;
  final String? error;

  ClipsState({
    this.isLoading = false,
    this.clips = const [],
    this.error,
  });

  ClipsState copyWith({
    bool? isLoading,
    List<VideoModel>? clips,
    String? error,
  }) {
    return ClipsState(
      isLoading: isLoading ?? this.isLoading,
      clips: clips ?? this.clips,
      error: error,
    );
  }
}

class ClipsNotifier extends StateNotifier<ClipsState> {
  final Ref _ref;

  ClipsNotifier(this._ref) : super(ClipsState(isLoading: true)) {
    _fetchClips();
  }

  Future<void> _fetchClips() async {
    try {
      final mediaService = _ref.read(mediaServiceProvider);
      // Fetch specifically from the "Clips" category
      final clips = await mediaService.getCategoryVideos('clips');
      
      // If we couldn't find any clips, we'll try to fallback to any videos
      if (clips.isEmpty) {
         final homeFeed = await mediaService.getHomeFeedParsed();
         final all = homeFeed.categories.expand((c) => c.videos).toList();
         all.shuffle();
         state = state.copyWith(isLoading: false, clips: all);
      } else {
         state = state.copyWith(isLoading: false, clips: clips);
      }
    } catch (e) {
      // Fall back to any active videos so the Clips tab still plays content
      try {
        final mediaService = _ref.read(mediaServiceProvider);
        final homeFeed = await mediaService.getHomeFeedParsed();
        final all = [
          ...homeFeed.featuredVideos,
          ...homeFeed.categories.expand((c) => c.videos),
        ];
        all.shuffle();
        state = state.copyWith(isLoading: false, clips: all, error: null);
      } catch (_) {
        state = state.copyWith(isLoading: false, error: e.toString());
      }
    }
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, error: null);
    await _fetchClips();
  }
}

final clipsProvider = StateNotifierProvider<ClipsNotifier, ClipsState>((ref) {
  return ClipsNotifier(ref);
});
