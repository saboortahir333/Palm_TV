import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';
import 'clips_cdn_diagnostics.dart';
import 'clips_disk_cache.dart';

/// Partial byte-range / first-segment prefetch into the shared disk cache.
class ClipsMediaPrefetcher {
  ClipsMediaPrefetcher(
    this._cache, {
    ClipsCdnDiagnostics? diagnostics,
  }) : _diagnostics = diagnostics ?? ClipsCdnDiagnostics();

  final ClipsDiskCache _cache;
  final ClipsCdnDiagnostics _diagnostics;
  final Set<String> _inspected = {};
  final Set<String> _inFlight = {};

  bool isWarmed(String url) =>
      _cache.hasLeadIn(url, minBytes: 64 * 1024);

  /// Prefetch lead-in bytes into [ClipsDiskCache] (shared with playback proxy).
  Future<void> prefetchPartial(
    String url, {
    required int byteBudget,
  }) async {
    if (url.isEmpty || byteBudget <= 0) return;
    if (_cache.hasLeadIn(url, minBytes: byteBudget ~/ 2)) return;
    if (_inFlight.contains(url)) return;

    _inFlight.add(url);
    try {
      if (!_inspected.contains(url)) {
        _inspected.add(url);
        unawaited(_diagnostics.inspectUrl(url));
      }

      if (ApiEndpoints.isHlsUrl(url)) {
        await _prefetchHlsLeadIn(url, byteBudget);
      } else {
        await _cache.prefetchRange(url, start: 0, end: byteBudget - 1);
      }
    } catch (e) {
      debugPrint('ClipsMediaPrefetcher.prefetchPartial failed: $e');
    } finally {
      _inFlight.remove(url);
    }
  }

  Future<void> _prefetchHlsLeadIn(String masterUrl, int byteBudget) async {
    await _cache.prefetchRange(masterUrl, start: 0, end: 32 * 1024);

    final masterBytes = await _cache.readCachedRange(
      masterUrl,
      start: 0,
      end: 32 * 1024,
    );
    if (masterBytes == null) return;

    final masterBody = String.fromCharCodes(masterBytes);
    final mediaPlaylistUrl = _firstMediaPlaylistUrl(masterUrl, masterBody);
    if (mediaPlaylistUrl == null) return;

    await _cache.prefetchRange(mediaPlaylistUrl, start: 0, end: 32 * 1024);
    final playlistBytes = await _cache.readCachedRange(
      mediaPlaylistUrl,
      start: 0,
      end: 32 * 1024,
    );
    if (playlistBytes == null) return;

    final segmentUrl =
        _firstSegmentUrl(mediaPlaylistUrl, String.fromCharCodes(playlistBytes));
    if (segmentUrl == null) return;

    await _cache.prefetchRange(
      segmentUrl,
      start: 0,
      end: byteBudget - 1,
    );
  }

  String? _firstMediaPlaylistUrl(String masterUrl, String body) {
    final base = Uri.parse(masterUrl);
    for (final rawLine in body.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.endsWith('.m3u8') || line.contains('.m3u8')) {
        return base.resolve(line).toString();
      }
    }
    return null;
  }

  String? _firstSegmentUrl(String playlistUrl, String body) {
    final base = Uri.parse(playlistUrl);
    for (final rawLine in body.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      return base.resolve(line).toString();
    }
    return null;
  }
}
