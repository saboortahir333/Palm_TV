import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';
import 'clips_cache_config.dart';
import 'clips_disk_cache.dart';

/// Localhost proxy so ExoPlayer/AVPlayer read the same on-disk bytes as prefetch.
class ClipsCacheProxy {
  ClipsCacheProxy(this._cache);

  final ClipsDiskCache _cache;
  HttpServer? _server;
  int _port = 0;
  final Map<String, Future<void>> _locks = {};

  int get port => _port;
  bool get isRunning => _server != null;

  Future<void> start() async {
    if (_server != null) return;
    _server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
      shared: true,
    );
    _port = _server!.port;
    unawaited(_server!.forEach(_handle));
    debugPrint('[ClipsCacheProxy] listening on ${ClipsCacheConfig.proxyHost}:$_port');
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _port = 0;
  }

  /// Playback URI that routes through the shared disk cache.
  Uri playUri(String originalUrl) {
    if (!isRunning) {
      throw StateError('ClipsCacheProxy not started');
    }
    final encoded = base64Url.encode(utf8.encode(originalUrl));
    return Uri(
      scheme: 'http',
      host: ClipsCacheConfig.proxyHost,
      port: _port,
      path: '/v',
      queryParameters: {'u': encoded},
    );
  }

  String _decodeUrl(String encoded) =>
      utf8.decode(base64Url.decode(encoded));

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        request.response.statusCode = HttpStatus.methodNotAllowed;
        await request.response.close();
        return;
      }

      final encoded = request.uri.queryParameters['u'];
      if (encoded == null) {
        request.response.statusCode = HttpStatus.badRequest;
        await request.response.close();
        return;
      }

      final originalUrl = _decodeUrl(encoded);
      if (!_isAllowedUrl(originalUrl)) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }

      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      final (start, end) = _parseRange(rangeHeader);

      await _withLock(originalUrl, () async {
        if (request.method == 'HEAD') {
          await _handleHead(request, originalUrl);
          return;
        }

        if (ApiEndpoints.isHlsUrl(originalUrl) &&
            !originalUrl.toLowerCase().contains('.ts') &&
            !originalUrl.toLowerCase().contains('.m4s')) {
          await _handlePlaylist(request, originalUrl);
          return;
        }

        await _handleBytes(request, originalUrl, start: start, end: end);
      });
    } catch (e, st) {
      debugPrint('ClipsCacheProxy request failed: $e\n$st');
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  bool _isAllowedUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return uri.scheme == 'http' || uri.scheme == 'https';
  }

  Future<void> _withLock(String url, Future<void> Function() action) {
    final existing = _locks[url];
    final completer = Completer<void>();
    _locks[url] = completer.future;

    Future<void> run() async {
      try {
        if (existing != null) await existing;
        await action();
      } finally {
        completer.complete();
        if (identical(_locks[url], completer.future)) {
          _locks.remove(url);
        }
      }
    }

    unawaited(run());
    return completer.future;
  }

  (int? start, int? end) _parseRange(String? header) {
    if (header == null) return (null, null);
    final match = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(header);
    if (match == null) return (null, null);
    final start = int.parse(match.group(1)!);
    final endRaw = match.group(2);
    final end = endRaw == null || endRaw.isEmpty ? null : int.parse(endRaw);
    return (start, end);
  }

  Future<void> _handleHead(HttpRequest request, String url) async {
    _cache.touch(url);
    final cached = _cache.cachedBytes(url);
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.set('Accept-Ranges', 'bytes');
    if (cached > 0) {
      request.response.headers.set('Content-Length', '$cached');
    }
    await request.response.close();
  }

  Future<void> _handlePlaylist(HttpRequest request, String url) async {
    final bytes = await _cache.readOrFetchRange(
      url,
      start: 0,
      end: 64 * 1024,
    );
    final body = utf8.decode(bytes, allowMalformed: true);
    final rewritten = _rewritePlaylist(body, url);
    final out = utf8.encode(rewritten);
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType(
      'application',
      'vnd.apple.mpegurl',
    );
    request.response.headers.set('Cache-Control', 'no-cache');
    request.response.contentLength = out.length;
    request.response.add(out);
    await request.response.close();
  }

  String _rewritePlaylist(String body, String baseUrl) {
    // NOTE: #EXT-X-KEY URIs are not rewritten. No current/near-term clip content
    // uses encrypted HLS (AES-128/DRM). If that changes, route key URLs through
    // playUri() the same way segment lines are rewritten below.
    final base = Uri.parse(baseUrl);
    final buffer = StringBuffer();
    for (final rawLine in body.split('\n')) {
      final line = rawLine.trimRight();
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        buffer.writeln(line);
        continue;
      }
      final absolute = base.resolve(trimmed).toString();
      buffer.writeln(playUri(absolute).toString());
    }
    return buffer.toString();
  }

  Future<void> _handleBytes(
    HttpRequest request,
    String url, {
    int? start,
    int? end,
  }) async {
    final effectiveStart = start ?? 0;
    final fetchEnd = end ?? (effectiveStart + 512 * 1024);
  await _cache.prefetchRange(
      url,
      start: effectiveStart,
      end: fetchEnd,
    );

    final cached = await _cache.readCachedRange(
      url,
      start: effectiveStart,
      end: fetchEnd,
    );
    if (cached == null || cached.isEmpty) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final totalCached = _cache.cachedBytes(url);
    final isPartial = start != null || end != null;
    request.response.statusCode =
        isPartial ? HttpStatus.partialContent : HttpStatus.ok;
    request.response.headers.set('Accept-Ranges', 'bytes');
    if (isPartial) {
      final actualEnd = effectiveStart + cached.length - 1;
      request.response.headers.set(
        'Content-Range',
        'bytes $effectiveStart-$actualEnd/$totalCached',
      );
    }
    request.response.contentLength = cached.length;
    request.response.add(cached);
    await request.response.close();
  }
}
