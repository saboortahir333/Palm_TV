import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';
import 'auth_provider.dart';
import 'watch_progress_provider.dart';
import 'dart:developer';

final userDataProvider =
    StateNotifierProvider<UserDataNotifier, UserDataState>((ref) {
  return UserDataNotifier(ref);
});

class UserDataState {
  final bool isLoading;
  final List<dynamic> favorites;
  final List<dynamic> watchHistory;

  UserDataState({
    this.isLoading = false,
    this.favorites = const [],
    this.watchHistory = const [],
  });

  UserDataState copyWith({
    bool? isLoading,
    List<dynamic>? favorites,
    List<dynamic>? watchHistory,
  }) {
    return UserDataState(
      isLoading: isLoading ?? this.isLoading,
      favorites: favorites ?? this.favorites,
      watchHistory: watchHistory ?? this.watchHistory,
    );
  }

  bool isFavoriteVideo(int videoId) {
    return favorites.any((item) {
      if (item is! Map) return false;
      if (item['live_channel_id'] != null) return false;
      final id = item['video_id'] ?? item['video']?['id'];
      return id != null && id.toString() == videoId.toString();
    });
  }

  bool isFavoriteLiveChannel(int channelId) {
    return favorites.any((item) {
      if (item is! Map) return false;
      final id = item['live_channel_id'] ?? item['live_channel']?['id'];
      return id != null && id.toString() == channelId.toString();
    });
  }
}

class UserDataNotifier extends StateNotifier<UserDataState> {
  final Ref _ref;
  ApiClient get _apiClient => _ref.read(apiClientProvider);

  UserDataNotifier(this._ref) : super(UserDataState());

  static const _historyTtl = Duration(hours: 24);

  /// Fetch favorites + history in parallel. On failure, keep last good data
  /// so a slow/timeout response does not wipe My List on Profile.
  Future<void> fetchUserData({bool silent = false}) async {
    if (!silent) {
      state = state.copyWith(isLoading: true);
    }

    final results = await Future.wait([
      _safeGetList('v1/favorites'),
      _safeGetList('v1/watch-history'),
    ]);

    final favorites = results[0];
    final watchHistory = results[1];

    state = state.copyWith(
      isLoading: false,
      // Only replace when the request succeeded — never clear on timeout.
      favorites: favorites ?? state.favorites,
      watchHistory: watchHistory != null
          ? _keepLastDay(watchHistory)
          : _keepLastDay(state.watchHistory),
    );

    final mergedHistory = watchHistory != null
        ? _keepLastDay(watchHistory)
        : _keepLastDay(state.watchHistory);
    // ignore: unawaited_futures
    _ref.read(watchProgressProvider.notifier).mergeFromServerHistory(mergedHistory);
  }

  Future<List<dynamic>?> _safeGetList(String path) async {
    try {
      final response = await _apiClient.dio.get(path);
      final raw = response.data['data'];
      if (raw is! List) return [];
      return raw.map((e) {
        if (e is Map<String, dynamic>) return e;
        if (e is Map) return Map<String, dynamic>.from(e);
        return e;
      }).toList();
    } catch (e) {
      log('Error fetching $path: $e');
      return null;
    }
  }

  /// Drop entries older than 24 hours (client-side safety net).
  List<dynamic> _keepLastDay(List<dynamic> items) {
    final cutoff = DateTime.now().subtract(_historyTtl);
    return items.where((item) {
      if (item is! Map) return false;
      final raw = item['updated_at'] ?? item['created_at'];
      if (raw == null) return true;
      final at = DateTime.tryParse(raw.toString());
      if (at == null) return true;
      return !at.toLocal().isBefore(cutoff);
    }).toList();
  }

  /// Instantly mirror a playback progress save into Profile watch history.
  void upsertWatchHistory({
    required int videoId,
    required int positionSeconds,
    int? episodeId,
    Map<String, dynamic>? videoJson,
  }) {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final existing = List<dynamic>.from(state.watchHistory);
    final epKey = episodeId ?? 0;

    final idx = existing.indexWhere((item) {
      if (item is! Map) return false;
      final id = item['video_id'] ?? item['video']?['id'];
      final itemEp = int.tryParse('${item['episode_id'] ?? 0}') ?? 0;
      return id != null &&
          id.toString() == videoId.toString() &&
          itemEp == epKey;
    });

    final entry = <String, dynamic>{
      'id': idx >= 0 && existing[idx] is Map
          ? (existing[idx] as Map)['id']
          : videoId,
      'video_id': videoId,
      if (epKey > 0) 'episode_id': epKey,
      'position_seconds': positionSeconds,
      'updated_at': nowIso,
      'video': videoJson ??
          (idx >= 0 && existing[idx] is Map
              ? (existing[idx] as Map)['video']
              : null) ??
          {
            'id': videoId,
            'title': 'Video',
            'description': '',
            'thumbnail_path': null,
            'video_url': '',
            'video_type': 'vod',
            'is_featured': false,
            'is_active': true,
            'streams': [],
          },
    };

    if (idx >= 0) {
      existing.removeAt(idx);
    }
    existing.insert(0, entry);

    state = state.copyWith(watchHistory: _keepLastDay(existing));

    // Keep thumbnail progress bars in sync with Profile history writes.
    final duration = int.tryParse('${videoJson?['duration'] ?? ''}');
    // ignore: unawaited_futures
    _ref.read(watchProgressProvider.notifier).save(
          videoId: videoId,
          episodeId: episodeId,
          positionSeconds: positionSeconds,
          durationSeconds: duration,
        );
  }

  /// Toggle My List instantly in UI, then sync with server.
  /// Returns the new favorite state, or null on hard failure.
  Future<bool?> toggleFavorite({
    required int videoId,
    Map<String, dynamic>? videoJson,
  }) async {
    final currentlyFav = state.isFavoriteVideo(videoId);
    final previous = List<dynamic>.from(state.favorites);

    if (currentlyFav) {
      state = state.copyWith(
        favorites: state.favorites.where((item) {
          if (item is! Map) return true;
          if (item['live_channel_id'] != null) return true;
          final id = item['video_id'] ?? item['video']?['id'];
          return id == null || id.toString() != videoId.toString();
        }).toList(),
      );
    } else {
      final entry = <String, dynamic>{
        'video_id': videoId,
        'video': videoJson ??
            {
              'id': videoId,
              'title': 'Video',
              'description': '',
              'thumbnail_path': null,
              'video_url': '',
              'video_type': 'vod',
              'is_featured': false,
              'is_active': true,
              'streams': [],
            },
      };
      state = state.copyWith(favorites: [entry, ...state.favorites]);
    }

    try {
      final response = await _apiClient.dio.post(
        'v1/favorites',
        data: {'video_id': videoId},
      );
      final isFav = response.data['is_favorite'] == true;

      if (isFav != !currentlyFav) {
        await fetchUserData(silent: true);
      }

      return isFav;
    } catch (e) {
      log('Error toggling favorite: $e');
      state = state.copyWith(favorites: previous);
      return null;
    }
  }

  /// Toggle a live channel in My List.
  Future<bool?> toggleLiveFavorite({
    required int liveChannelId,
    Map<String, dynamic>? channelJson,
  }) async {
    final currentlyFav = state.isFavoriteLiveChannel(liveChannelId);
    final previous = List<dynamic>.from(state.favorites);

    if (currentlyFav) {
      state = state.copyWith(
        favorites: state.favorites.where((item) {
          if (item is! Map) return true;
          final id = item['live_channel_id'] ?? item['live_channel']?['id'];
          return id == null || id.toString() != liveChannelId.toString();
        }).toList(),
      );
    } else {
      final entry = <String, dynamic>{
        'live_channel_id': liveChannelId,
        'live_channel': channelJson ??
            {
              'id': liveChannelId,
              'name': 'Live channel',
              'slug': '',
              'category': '',
              'is_active': true,
              'is_featured': false,
              'source_type': 'hls',
            },
      };
      state = state.copyWith(favorites: [entry, ...state.favorites]);
    }

    try {
      final response = await _apiClient.dio.post(
        'v1/favorites',
        data: {'live_channel_id': liveChannelId},
      );
      final isFav = response.data['is_favorite'] == true;

      if (isFav != !currentlyFav) {
        await fetchUserData(silent: true);
      }

      return isFav;
    } catch (e) {
      log('Error toggling live favorite: $e');
      state = state.copyWith(favorites: previous);
      return null;
    }
  }

  /// Ensure video is in My List (used by "Love this!" heart rating).
  Future<bool> ensureFavorite({
    required int videoId,
    Map<String, dynamic>? videoJson,
  }) async {
    if (state.isFavoriteVideo(videoId)) return true;
    final result = await toggleFavorite(videoId: videoId, videoJson: videoJson);
    return result == true;
  }
}
