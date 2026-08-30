import 'package:flutter/foundation.dart';

import 'clips_network_policy.dart';

class ClipsQoeSample {
  ClipsQoeSample({
    required this.ttffMs,
    required this.warmed,
    required this.diskCacheHit,
    required this.preloadSlotHit,
    required this.tier,
    required this.timestamp,
  });

  final int ttffMs;
  final bool warmed;
  final bool diskCacheHit;
  final bool preloadSlotHit;
  final ClipsNetworkTier tier;
  final DateTime timestamp;
}

class ClipsQoeBucketStats {
  const ClipsQoeBucketStats({
    required this.count,
    required this.avgMs,
    required this.p50Ms,
  });

  final int count;
  final double avgMs;
  final int p50Ms;

  static const empty = ClipsQoeBucketStats(count: 0, avgMs: 0, p50Ms: 0);
}

/// QoE metrics with per-tier + cache-hit breakdown.
///
/// Telemetry is debug/profile-only via [debugPrint] — acceptable for current
/// testing phase; no persistence or analytics pipeline yet.
class ClipsPlaybackTelemetry {
  int enrichFallbacks = 0;
  int rebufferEvents = 0;

  final List<ClipsQoeSample> _samples = [];
  final Map<int, DateTime> _activationStarted = {};

  void markActivationStart(int index) {
    _activationStarted[index] = DateTime.now();
  }

  void markFirstFrame(
    int index, {
    required bool warmed,
    required bool diskCacheHit,
    required bool preloadSlotHit,
    required ClipsNetworkTier tier,
  }) {
    final started = _activationStarted.remove(index);
    if (started == null) return;

    final ms = DateTime.now().difference(started).inMilliseconds;
    _samples.add(
      ClipsQoeSample(
        ttffMs: ms,
        warmed: warmed,
        diskCacheHit: diskCacheHit,
        preloadSlotHit: preloadSlotHit,
        tier: tier,
        timestamp: DateTime.now(),
      ),
    );

    debugPrint(
      '[ClipsQoE] ttff=${ms}ms slotHit=$preloadSlotHit diskHit=$diskCacheHit '
      'warmed=$warmed tier=${tier.name}',
    );

    if (_samples.length % 10 == 0) {
      logSummaryReport();
    }
  }

  void markEnrichFallback(int videoId) {
    enrichFallbacks++;
    debugPrint(
      '[ClipsQoE] enrich fallback for video=$videoId (total=$enrichFallbacks)',
    );
  }

  void markRebuffer() {
    rebufferEvents++;
    debugPrint('[ClipsQoE] rebuffer (total=$rebufferEvents)');
  }

  double get diskCacheHitRate {
    if (_samples.isEmpty) return 0;
    return _samples.where((s) => s.diskCacheHit).length / _samples.length;
  }

  double get preloadHitRate {
    if (_samples.isEmpty) return 0;
    return _samples.where((s) => s.preloadSlotHit).length / _samples.length;
  }

  ClipsQoeBucketStats statsFor({
    required bool preloadSlotHit,
    required ClipsNetworkTier tier,
  }) {
    final bucket = _samples
        .where((s) => s.preloadSlotHit == preloadSlotHit && s.tier == tier)
        .map((s) => s.ttffMs)
        .toList()
      ..sort();
    if (bucket.isEmpty) return ClipsQoeBucketStats.empty;
    final sum = bucket.fold<int>(0, (a, b) => a + b);
    final p50 = bucket[bucket.length ~/ 2];
    return ClipsQoeBucketStats(
      count: bucket.length,
      avgMs: sum / bucket.length,
      p50Ms: p50,
    );
  }

  ClipsQoeBucketStats diskWarmStatsFor(ClipsNetworkTier tier) {
    final bucket = _samples
        .where((s) => !s.preloadSlotHit && s.diskCacheHit && s.tier == tier)
        .map((s) => s.ttffMs)
        .toList()
      ..sort();
    if (bucket.isEmpty) return ClipsQoeBucketStats.empty;
    final sum = bucket.fold<int>(0, (a, b) => a + b);
    return ClipsQoeBucketStats(
      count: bucket.length,
      avgMs: sum / bucket.length,
      p50Ms: bucket[bucket.length ~/ 2],
    );
  }

  void logSummaryReport() {
    final wifiSlot = statsFor(
      preloadSlotHit: true,
      tier: ClipsNetworkTier.good,
    );
    final wifiCold = statsFor(
      preloadSlotHit: false,
      tier: ClipsNetworkTier.good,
    );
    final wifiDiskWarm = diskWarmStatsFor(ClipsNetworkTier.good);
    final cellSlot = statsFor(
      preloadSlotHit: true,
      tier: ClipsNetworkTier.constrained,
    );
    final cellCold = statsFor(
      preloadSlotHit: false,
      tier: ClipsNetworkTier.constrained,
    );
    final cellDiskWarm = diskWarmStatsFor(ClipsNetworkTier.constrained);

    final scrollBack = _samples.where((s) => s.diskCacheHit).toList();
    final scrollBackAvg = scrollBack.isEmpty
        ? 0.0
        : scrollBack.map((s) => s.ttffMs).reduce((a, b) => a + b) /
            scrollBack.length;

    debugPrint(
      '[ClipsQoE Summary]\n'
      '  WiFi  slot-swap avg=${wifiSlot.avgMs.toStringAsFixed(0)}ms (n=${wifiSlot.count}) '
      'cold-init avg=${wifiCold.avgMs.toStringAsFixed(0)}ms (n=${wifiCold.count}) '
      'disk-warm cold avg=${wifiDiskWarm.avgMs.toStringAsFixed(0)}ms (n=${wifiDiskWarm.count})\n'
      '  Cell  slot-swap avg=${cellSlot.avgMs.toStringAsFixed(0)}ms (n=${cellSlot.count}) '
      'cold-init avg=${cellCold.avgMs.toStringAsFixed(0)}ms (n=${cellCold.count}) '
      'disk-warm cold avg=${cellDiskWarm.avgMs.toStringAsFixed(0)}ms (n=${cellDiskWarm.count})\n'
      '  Preload slot hit rate: ${(preloadHitRate * 100).toStringAsFixed(1)}%\n'
      '  Disk cache hit rate: ${(diskCacheHitRate * 100).toStringAsFixed(1)}%\n'
      '  Scroll-back avg TTFF: ${scrollBackAvg.toStringAsFixed(0)}ms\n'
      '  Enrich fallbacks: $enrichFallbacks  Rebuffers: $rebufferEvents',
    );
  }
}
