import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:palm_tv/core/constants/api_endpoints.dart';
import 'package:palm_tv/core/models/video_quality_preference.dart';
import 'package:palm_tv/models/stream_model.dart';

/// Resolves a playable URL to a concrete HLS media playlist (or stream URL)
/// matching the user's quality preference.
///
/// Opening a master playlist lets ABR thrash between renditions and causes
/// endless buffering on media_kit/mpv. Pinning to one variant fixes that
/// without dropping the requested quality.
class HlsQualityResolver {
  HlsQualityResolver({Dio? dio, bool liveTimeouts = false})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: Duration(seconds: liveTimeouts ? 18 : 12),
                receiveTimeout: Duration(seconds: liveTimeouts ? 28 : 20),
                followRedirects: true,
                responseType: ResponseType.plain,
                headers: const {
                  'Accept': '*/*',
                  'User-Agent': 'PalmTV/1.0',
                },
              ),
            );

  final Dio _dio;

  /// Picks the best URL for [preference] from optional discrete [streams]
  /// and/or an HLS master at [playUrl].
  ///
  /// For live, [isLive] applies the live Auto height (360p) and [maxHeightCap]
  /// (API hint / recovery step-down). Live never falls back to an unpinned
  /// master on fetch failure — callers should step quality down instead.
  Future<String> resolve({
    required String playUrl,
    required VideoQualityPreference preference,
    List<StreamModel> streams = const [],
    bool isLive = false,
    int? maxHeightCap,
  }) async {
    if (playUrl.isEmpty) return playUrl;

    // VOD Auto: skip pre-fetch variant pin — opening the master lets mpv ABR
    // start immediately (Premium / fast networks). Explicit picks still pin.
    if (!isLive &&
        preference == VideoQualityPreference.auto &&
        ApiEndpoints.isHlsUrl(playUrl)) {
      return playUrl;
    }

    final target = preference.effectiveTargetHeight(
      isLive: isLive,
      maxHeightCap: maxHeightCap,
    );

    // Prefer discrete API streams when they carry usable resolution labels.
    final fromStreams = _pickFromStreams(streams, target);
    if (fromStreams != null && fromStreams.isNotEmpty) {
      if (ApiEndpoints.isHlsUrl(fromStreams)) {
        return _resolveHlsMaster(
          fromStreams,
          target,
          isLive: isLive,
          preferLowest: false,
        );
      }
      return fromStreams;
    }

    if (!ApiEndpoints.isHlsUrl(playUrl)) return playUrl;

    return _resolveHlsMaster(
      playUrl,
      target,
      isLive: isLive,
      preferLowest: false,
    );
  }

  /// Pins the lowest-bandwidth / lowest-height variant (live recovery).
  Future<String> resolveLowest(String playUrl) async {
    if (playUrl.isEmpty || !ApiEndpoints.isHlsUrl(playUrl)) return playUrl;
    return _resolveHlsMaster(
      playUrl,
      140,
      isLive: true,
      preferLowest: true,
    );
  }

  String? _pickFromStreams(List<StreamModel> streams, int targetHeight) {
    if (streams.isEmpty) return null;

    final scored = <({String url, int height, int priority})>[];
    for (final s in streams) {
      if (s.url.isEmpty) continue;
      final h = VideoQualityPreference.heightFromResolutionLabel(s.resolution);
      if (h == null) continue;
      scored.add((url: s.url, height: h, priority: s.priority));
    }
    if (scored.isEmpty) return null;

    return _bestUrl(
      scored
          .map((e) => (url: e.url, height: e.height, bandwidth: 0))
          .toList(),
      targetHeight,
      preferLowest: false,
    );
  }

  Future<String> _resolveHlsMaster(
    String url,
    int targetHeight, {
    required bool isLive,
    required bool preferLowest,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < (isLive ? 3 : 1); attempt++) {
      try {
        final body = await _fetchText(url);
        if (!body.contains('#EXT-X-STREAM-INF')) {
          // Already a media playlist.
          return url;
        }

        final variants = _parseVariants(body, url);
        if (variants.isEmpty) return url;

        return _bestUrl(
              variants,
              targetHeight,
              preferLowest: preferLowest,
            ) ??
            url;
      } catch (e) {
        lastError = e;
        if (!isLive || attempt == 2) break;
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }

    if (isLive) {
      // Do not return an unpinned master for live — that often locks a heavy
      // ABR path with hls-bitrate=no and never starts on slow networks.
      throw lastError ?? Exception('Unable to resolve live HLS variant');
    }

    // VOD: fall back to original URL so playback can still start.
    return url;
  }

  List<({String url, int height, int bandwidth})> _parseVariants(
    String masterBody,
    String masterUrl,
  ) {
    final lines = const LineSplitter().convert(masterBody);
    final variants = <({String url, int height, int bandwidth})>[];

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;

      final bandwidth = _attrInt(line, 'BANDWIDTH') ?? 0;
      final resolution = _attr(line, 'RESOLUTION');
      int? height;
      if (resolution != null && resolution.contains('x')) {
        height = int.tryParse(resolution.split('x').last);
      }
      // NAME="720" etc.
      height ??= VideoQualityPreference.heightFromResolutionLabel(
        _attr(line, 'NAME'),
      );

      for (var j = i + 1; j < lines.length; j++) {
        final uriLine = lines[j].trim();
        if (uriLine.isEmpty || uriLine.startsWith('#')) continue;
        variants.add((
          url: _resolveUrl(masterUrl, uriLine),
          height: height ?? 0,
          bandwidth: bandwidth,
        ));
        break;
      }
    }

    return variants;
  }

  /// Approximate max bitrate (bps) for a height cap when RESOLUTION is missing.
  static int _bandwidthCapForHeight(int targetHeight) {
    if (targetHeight <= 140) return 250000;
    if (targetHeight <= 240) return 500000;
    if (targetHeight <= 360) return 1000000;
    if (targetHeight <= 480) return 1800000;
    if (targetHeight <= 720) return 3500000;
    return 6000000;
  }

  /// Closest height at or below [targetHeight]; otherwise the lowest available.
  ///
  /// When variants omit RESOLUTION (height=0), pick by BANDWIDTH under an
  /// approximate cap for the preference — never the highest bitrate.
  String? _bestUrl(
    List<({String url, int height, int bandwidth})> variants,
    int targetHeight, {
    required bool preferLowest,
  }) {
    if (variants.isEmpty) return null;

    final withHeight = variants.where((v) => v.height > 0).toList();
    if (withHeight.isEmpty) {
      final pool = List<({String url, int height, int bandwidth})>.from(
        variants,
      );
      if (preferLowest) {
        pool.sort((a, b) => a.bandwidth.compareTo(b.bandwidth));
        return pool.first.url;
      }
      final cap = _bandwidthCapForHeight(targetHeight);
      final underCap = pool.where((v) => v.bandwidth <= cap).toList();
      final candidates = underCap.isNotEmpty ? underCap : pool;
      candidates.sort((a, b) => b.bandwidth.compareTo(a.bandwidth));
      return candidates.first.url;
    }

    if (preferLowest) {
      withHeight.sort((a, b) {
        final h = a.height.compareTo(b.height);
        if (h != 0) return h;
        return a.bandwidth.compareTo(b.bandwidth);
      });
      return withHeight.first.url;
    }

    final atOrBelow =
        withHeight.where((v) => v.height <= targetHeight).toList();
    if (atOrBelow.isNotEmpty) {
      // Prefer tallest ≤ cap; among equals prefer the *lower* bitrate so
      // "360p" does not silently open a heavy encode of the same height.
      atOrBelow.sort((a, b) {
        final h = b.height.compareTo(a.height);
        if (h != 0) return h;
        return a.bandwidth.compareTo(b.bandwidth);
      });
      return atOrBelow.first.url;
    }

    // Nothing ≤ target (e.g. user asked 140p but lowest is 240p) → lowest.
    withHeight.sort((a, b) {
      final h = a.height.compareTo(b.height);
      if (h != 0) return h;
      return a.bandwidth.compareTo(b.bandwidth);
    });
    return withHeight.first.url;
  }

  Future<String> _fetchText(String url) async {
    final response = await _dio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain),
    );
    final data = response.data;
    if (data == null || data.isEmpty) {
      throw Exception('Empty HLS playlist');
    }
    return data;
  }

  String _resolveUrl(String base, String relative) {
    final cleaned = relative.trim();
    if (cleaned.startsWith('http://') || cleaned.startsWith('https://')) {
      return cleaned;
    }
    return Uri.parse(base).resolve(cleaned).toString();
  }

  String? _attr(String line, String name) {
    final match = RegExp(
      '$name=([^,]+)',
      caseSensitive: false,
    ).firstMatch(line);
    if (match == null) return null;
    return match.group(1)?.replaceAll('"', '');
  }

  int? _attrInt(String line, String name) {
    return int.tryParse(_attr(line, name) ?? '');
  }
}
