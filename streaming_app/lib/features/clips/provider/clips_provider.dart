import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/media_service.dart';
import '../../../models/video_model.dart';
import '../../home/provider/home_feed_provider.dart';
import '../controller/clips_playback.dart';

class ClipsState {
  final bool isLoading;
  final bool isLoadingMore;
  final List<VideoModel> clips;
  final String? error;
  final int page;
  final bool hasMore;

  const ClipsState({
    this.isLoading = false,
    this.isLoadingMore = false,
    this.clips = const [],
    this.error,
    this.page = 1,
    this.hasMore = true,
  });

  ClipsState copyWith({
    bool? isLoading,
    bool? isLoadingMore,
    List<VideoModel>? clips,
    String? error,
    int? page,
    bool? hasMore,
  }) {
    return ClipsState(
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      clips: clips ?? this.clips,
      error: error,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
    );
  }
}

/// Parses API `meta.has_more` — source of truth for clips pagination.
bool parseClipsHasMore(Object? meta) => MediaService.parseClipsHasMore(meta);

List<VideoModel> _dedupePlayable(Iterable<VideoModel> source) {
  final seen = <int>{};
  final out = <VideoModel>[];
  for (final video in source) {
    if (!video.isActive) continue;
    if (!video.isClip && !_looksLikeReel(video)) continue;
    if (!video.isYoutube && !_hasDirectPlayableUrl(video)) continue;
    if (!seen.add(video.id)) continue;
    out.add(video);
  }
  return out;
}

bool _hasDirectPlayableUrl(VideoModel video) {
  final url = video.clipPlayUrl ?? video.videoUrl;
  return url.trim().isNotEmpty;
}

/// Reels feed should only contain short progressive MP4, clip rows, or YouTube.
bool _looksLikeReel(VideoModel video) {
  if (video.isClip) return true;
  if (video.isYoutube) return true;

  final url = (video.clipPlayUrl ?? video.videoUrl).toLowerCase();
  if (url.contains('/shorts/')) return true;
  if (ApiEndpoints.isProgressiveMediaUrl(url)) {
    final duration = video.duration;
    if (duration == null || duration <= 0) return true;
    return duration <= 180;
  }

  return false;
}

class ClipsNotifier extends StateNotifier<ClipsState> {
  ClipsNotifier(this._ref) : super(const ClipsState(isLoading: true)) {
    _fetchClips(reset: true);
  }

  final Ref _ref;

  Future<void> _fetchClips({required bool reset}) async {
    try {
      final mediaService = _ref.read(mediaServiceProvider);
      final page = reset ? 1 : state.page + 1;

      final feed = await mediaService.getClips(page: page);
      var batch = _dedupePlayable(feed.videos);
      var hasMore = feed.hasMore;

      if (batch.isEmpty && reset) {
        batch = _dedupePlayable(
          await mediaService.getCategoryVideos('clips'),
        );
        hasMore = false;
      }

      final merged = reset
          ? batch
          : _dedupePlayable([...state.clips, ...batch]);

      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        clips: merged,
        error: null,
        page: page,
        hasMore: hasMore,
      );
      ClipsPlayback.retainUrlsForFeed(merged.map((v) => v.id));
    } catch (e) {
      if (reset) {
        try {
          final mediaService = _ref.read(mediaServiceProvider);
          final fallback = _dedupePlayable(
            await mediaService.getCategoryVideos('clips'),
          );
          state = state.copyWith(
            isLoading: false,
            isLoadingMore: false,
            clips: fallback,
            error: fallback.isEmpty ? e.toString() : null,
            page: 1,
            hasMore: false,
          );
          ClipsPlayback.retainUrlsForFeed(fallback.map((v) => v.id));
        } catch (_) {
          state = state.copyWith(
            isLoading: false,
            isLoadingMore: false,
            error: e.toString(),
          );
        }
      } else {
        state = state.copyWith(isLoadingMore: false, error: e.toString());
      }
    }
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, error: null, page: 1, hasMore: true);
    await _fetchClips(reset: true);
  }

  Future<void> loadMoreIfNeeded(int visibleIndex) async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    if (visibleIndex < state.clips.length - 3) return;
    state = state.copyWith(isLoadingMore: true, error: null);
    await _fetchClips(reset: false);
  }
}

final clipsProvider = StateNotifierProvider<ClipsNotifier, ClipsState>((ref) {
  return ClipsNotifier(ref);
});
