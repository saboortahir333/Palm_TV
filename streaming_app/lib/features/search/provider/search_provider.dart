import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/live_channel_model.dart';
import '../../../models/video_model.dart';
import '../../home/provider/home_feed_provider.dart';

class SearchState {
  final bool isLoading;
  final List<VideoModel> results;
  final List<LiveChannelModel> liveChannels;
  final String? error;

  SearchState({
    this.isLoading = false,
    this.results = const [],
    this.liveChannels = const [],
    this.error,
  });

  SearchState copyWith({
    bool? isLoading,
    List<VideoModel>? results,
    List<LiveChannelModel>? liveChannels,
    String? error,
  }) {
    return SearchState(
      isLoading: isLoading ?? this.isLoading,
      results: results ?? this.results,
      liveChannels: liveChannels ?? this.liveChannels,
      error: error,
    );
  }
}

class SearchNotifier extends StateNotifier<SearchState> {
  final Ref _ref;
  Timer? _debounceTimer;

  SearchNotifier(this._ref) : super(SearchState());

  void search(String query) {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) {
      state = SearchState();
      return;
    }

    // 1. Instant Local Search
    final homeFeed = _ref.read(homeFeedProvider).valueOrNull;
    List<VideoModel> localMatches = [];
    List<LiveChannelModel> localLive = [];
    if (homeFeed != null) {
      final allVideos = <VideoModel>[];
      for (final c in homeFeed.categories) {
        allVideos.addAll(c.videos);
      }

      final q = cleanQuery.toLowerCase();
      localMatches = allVideos
          .where((v) =>
              v.title.toLowerCase().contains(q) ||
              (v.description.toLowerCase().contains(q)))
          .toList();

      final seen = <int>{};
      localMatches = localMatches.where((v) => seen.add(v.id)).toList();

      localLive = homeFeed.liveChannels
          .where((c) =>
              c.name.toLowerCase().contains(q) ||
              c.category.toLowerCase().contains(q) ||
              c.slug.toLowerCase().contains(q))
          .toList();
    }

    state = state.copyWith(
      isLoading: true,
      error: null,
      results: localMatches,
      liveChannels: localLive,
    );

    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();

    _debounceTimer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final mediaService = _ref.read(mediaServiceProvider);
        final apiResults = await mediaService.search(cleanQuery);

        final merged = [...apiResults.videos];
        final apiIds = apiResults.videos.map((v) => v.id).toSet();
        for (final v in localMatches) {
          if (!apiIds.contains(v.id)) {
            merged.add(v);
          }
        }

        final liveMerged = [...apiResults.liveChannels];
        final liveIds = apiResults.liveChannels.map((c) => c.id).toSet();
        for (final c in localLive) {
          if (!liveIds.contains(c.id)) {
            liveMerged.add(c);
          }
        }

        state = state.copyWith(
          isLoading: false,
          results: merged,
          liveChannels: liveMerged,
        );
      } catch (e) {
        state = state.copyWith(isLoading: false, error: e.toString());
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}

final searchProvider =
    StateNotifierProvider<SearchNotifier, SearchState>((ref) {
  return SearchNotifier(ref);
});
