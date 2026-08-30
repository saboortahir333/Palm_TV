import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/hls_quality_resolver.dart';

/// Connection tier for reels — drives prefetch budget and initial quality.
enum ClipsNetworkTier {
  good,
  constrained,
  critical,
}

class ClipsNetworkPolicy {
  ClipsNetworkPolicy({
    Connectivity? connectivity,
    HlsQualityResolver? hlsResolver,
  })  : _connectivity = connectivity ?? Connectivity(),
        _hlsResolver = hlsResolver ?? HlsQualityResolver();

  final Connectivity _connectivity;
  final HlsQualityResolver _hlsResolver;

  ClipsNetworkTier _cachedTier = ClipsNetworkTier.good;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  final _tierChanges = StreamController<ClipsNetworkTier>.broadcast();

  ClipsNetworkTier get cachedTier => _cachedTier;

  Stream<ClipsNetworkTier> get tierChanges => _tierChanges.stream;

  void startListening() {
    _subscription ??= _connectivity.onConnectivityChanged.listen((_) async {
      final previous = _cachedTier;
      final next = await refresh();
      if (previous != next) {
        _tierChanges.add(next);
      }
    });
  }

  void dispose() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    unawaited(_tierChanges.close());
  }

  Future<ClipsNetworkTier> refresh() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _cachedTier = _tierFromResults(results);
    } catch (e) {
      debugPrint('ClipsNetworkPolicy.refresh failed: $e');
      _cachedTier = ClipsNetworkTier.constrained;
    }
    return _cachedTier;
  }

  bool isDegradation(ClipsNetworkTier from, ClipsNetworkTier to) {
    if (from == ClipsNetworkTier.good && to != ClipsNetworkTier.good) {
      return true;
    }
    if (from == ClipsNetworkTier.constrained &&
        to == ClipsNetworkTier.critical) {
      return true;
    }
    return false;
  }

  bool get shouldPrefetch => _cachedTier != ClipsNetworkTier.critical;

  /// Byte budget for adjacent partial prefetch (not full player buffers).
  int prefetchByteBudget(ClipsNetworkTier tier) {
    return switch (tier) {
      ClipsNetworkTier.good => 384 * 1024,
      ClipsNetworkTier.constrained => 192 * 1024,
      ClipsNetworkTier.critical => 0,
    };
  }

  /// Pick playback URL — always start HLS at the lowest rung for fast TTFF,
  /// then let ExoPlayer ABR upgrade once bandwidth is proven.
  Future<String> adaptPlayUrl(String url, {ClipsNetworkTier? tier}) async {
    if (!ApiEndpoints.isHlsUrl(url)) {
      return url;
    }
    try {
      return await _hlsResolver.resolveLowest(url);
    } catch (e) {
      debugPrint('ClipsNetworkPolicy.adaptPlayUrl failed: $e');
      return url;
    }
  }

  ClipsNetworkTier _tierFromResults(List<ConnectivityResult> results) {
    if (results.isEmpty ||
        results.every((r) => r == ConnectivityResult.none)) {
      return ClipsNetworkTier.critical;
    }

    final hasWifi = results.any(
      (r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.ethernet ||
          r == ConnectivityResult.vpn,
    );
    if (hasWifi) return ClipsNetworkTier.good;

    final hasMobile = results.any(
      (r) =>
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.other,
    );
    if (hasMobile) return ClipsNetworkTier.constrained;

    return ClipsNetworkTier.constrained;
  }
}
