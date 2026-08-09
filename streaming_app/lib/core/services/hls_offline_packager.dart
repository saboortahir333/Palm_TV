import 'dart:convert';

import 'package:dio/dio.dart';

/// Result of resolving an HLS playlist to a concrete, quality-pinned set of
/// segment URLs. Fetching the manifest is cheap and fast, so it is safe to
/// redo on every (re)start — that keeps segment fetching itself simple: each
/// segment is handed to the native background engine (see [DownloadService]),
/// which is what actually survives the app being killed.
class HlsPlan {
  HlsPlan({
    required this.mediaUrl,
    required this.mediaBody,
    required this.segmentUrls,
    required this.localNames,
  });

  final String mediaUrl;
  final String mediaBody;
  final List<String> segmentUrls;
  final List<String> localNames;
}

/// Resolves HLS master/media playlists to a concrete download plan, and
/// rewrites a media playlist to reference local segment filenames so
/// media_kit can play the pack fully offline. Actual segment bytes are
/// downloaded by the native background engine, not by this class.
class HlsOfflinePackager {
  HlsOfflinePackager({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(minutes: 1),
                followRedirects: true,
                responseType: ResponseType.plain,
                headers: const {
                  'Accept': '*/*',
                  'User-Agent': 'PalmTV/1.0',
                },
              ),
            );

  final Dio _dio;

  /// [targetHeight] caps the rendition taken from a master playlist so the
  /// offline copy matches the quality the user asked for.
  Future<HlsPlan> resolvePlan({
    required String playlistUrl,
    required int targetHeight,
  }) async {
    final resolvedMedia = await _resolveMediaPlaylist(
      playlistUrl,
      targetHeight: targetHeight,
    );
    final mediaUrl = resolvedMedia.url;
    final mediaBody = resolvedMedia.body;

    final segmentUrls = _parseSegmentUrls(mediaBody, mediaUrl);
    if (segmentUrls.isEmpty) {
      throw Exception('HLS playlist has no media segments');
    }

    final total = segmentUrls.length;
    final localNames = [
      for (var i = 0; i < total; i++)
        'seg_${i.toString().padLeft(5, '0')}${_segmentExt(segmentUrls[i])}',
    ];

    return HlsPlan(
      mediaUrl: mediaUrl,
      mediaBody: mediaBody,
      segmentUrls: segmentUrls,
      localNames: localNames,
    );
  }

  /// Rewrites [mediaBody] so every segment/init-segment URI points at the
  /// matching entry in [localNames], producing a playlist playable fully
  /// offline.
  String buildLocalPlaylist(String mediaBody, List<String> localNames) {
    return _rewritePlaylist(mediaBody, localNames);
  }

  Future<({String url, String body})> _resolveMediaPlaylist(
    String url, {
    required int targetHeight,
  }) async {
    var currentUrl = url;
    var body = await _fetchText(currentUrl);

    // Master playlist → pin the rendition the user asked for.
    if (body.contains('#EXT-X-STREAM-INF')) {
      final variant = _pickVariant(body, currentUrl, targetHeight);
      if (variant == null) {
        throw Exception('HLS master playlist has no variants');
      }
      currentUrl = variant;
      body = await _fetchText(currentUrl);
    }

    if (!body.contains('#EXTINF') && !body.contains('#EXT-X-MAP')) {
      throw Exception('Not a valid HLS media playlist');
    }

    return (url: currentUrl, body: body);
  }

  Future<String> _fetchText(String url) async {
    final response = await _dio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain),
    );
    final data = response.data;
    if (data == null || data.isEmpty) {
      throw Exception('Empty HLS playlist response');
    }
    return data;
  }

  /// Highest rendition at or below [targetHeight]; the lowest available when
  /// the ladder starts above it.
  String? _pickVariant(String masterBody, String masterUrl, int targetHeight) {
    final lines = const LineSplitter().convert(masterBody);
    final variants = <({int bandwidth, int? height, String url})>[];

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
      final bandwidth = _attrInt(line, 'BANDWIDTH') ?? 0;
      final resolution = _attr(line, 'RESOLUTION');
      int? height;
      if (resolution != null && resolution.contains('x')) {
        height = int.tryParse(resolution.split('x').last);
      }
      // Next non-empty, non-comment line is the URI.
      for (var j = i + 1; j < lines.length; j++) {
        final uriLine = lines[j].trim();
        if (uriLine.isEmpty || uriLine.startsWith('#')) continue;
        variants.add((
          bandwidth: bandwidth,
          height: height,
          url: _resolveUrl(masterUrl, uriLine),
        ));
        break;
      }
    }

    if (variants.isEmpty) return null;

    final withHeight = variants.where((v) => v.height != null).toList();
    if (withHeight.isNotEmpty) {
      final atOrBelow =
          withHeight.where((v) => v.height! <= targetHeight).toList();
      if (atOrBelow.isNotEmpty) {
        atOrBelow.sort((a, b) {
          final h = b.height!.compareTo(a.height!);
          if (h != 0) return h;
          return b.bandwidth.compareTo(a.bandwidth);
        });
        return atOrBelow.first.url;
      }

      // Ladder starts above the cap (asked for 240p, lowest is 360p).
      withHeight.sort((a, b) => a.height!.compareTo(b.height!));
      return withHeight.first.url;
    }

    // Only bandwidth is known: approximate the cap by position in the ladder.
    variants.sort((a, b) => a.bandwidth.compareTo(b.bandwidth));
    if (targetHeight >= 1080) return variants.last.url;
    if (targetHeight <= 240) return variants.first.url;
    return variants[variants.length ~/ 2].url;
  }

  List<String> _parseSegmentUrls(String mediaBody, String mediaUrl) {
    final lines = const LineSplitter().convert(mediaBody);
    final urls = <String>[];
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) {
        // EXT-X-MAP init segment
        if (line.startsWith('#EXT-X-MAP:')) {
          final uri = _attr(line, 'URI');
          if (uri != null && uri.isNotEmpty) {
            urls.add(_resolveUrl(mediaUrl, uri.replaceAll('"', '')));
          }
        }
        continue;
      }
      urls.add(_resolveUrl(mediaUrl, line));
    }
    return urls;
  }

  String _rewritePlaylist(String mediaBody, List<String> localNames) {
    final lines = const LineSplitter().convert(mediaBody);
    final out = <String>[];
    var segIndex = 0;

    for (final raw in lines) {
      final line = raw.trimRight();
      final trimmed = line.trim();

      if (trimmed.startsWith('#EXT-X-MAP:')) {
        if (segIndex >= localNames.length) {
          out.add(line);
          continue;
        }
        final local = localNames[segIndex++];
        // Replace URI="..." with local file name.
        final rewritten = trimmed.replaceFirst(
          RegExp(r'URI="[^"]*"'),
          'URI="$local"',
        );
        out.add(rewritten);
        continue;
      }

      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        // Drop absolute playlist URLs that would force online fetches.
        if (trimmed.startsWith('#EXT-X-MEDIA:') ||
            trimmed.startsWith('#EXT-X-I-FRAME-STREAM-INF')) {
          continue;
        }
        out.add(line);
        continue;
      }

      // Segment URI line
      if (segIndex < localNames.length) {
        out.add(localNames[segIndex++]);
      } else {
        out.add(line);
      }
    }

    return out.join('\n');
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

  String _segmentExt(String url) {
    final path = url.toLowerCase().split('?').first;
    if (path.endsWith('.m4s')) return '.m4s';
    if (path.endsWith('.mp4')) return '.mp4';
    if (path.endsWith('.aac')) return '.aac';
    if (path.endsWith('.vtt')) return '.vtt';
    return '.ts';
  }
}
