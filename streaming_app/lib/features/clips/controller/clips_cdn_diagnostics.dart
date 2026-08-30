import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';

/// CDN / origin header diagnostics for clip URLs.
class ClipsCdnDiagnostics {
  ClipsCdnDiagnostics({Dio? dio}) : _dio = dio ?? _defaultDio();

  static Dio _defaultDio() => Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
          followRedirects: true,
          validateStatus: (_) => true,
        ),
      );

  final Dio _dio;

  Future<void> inspectUrl(String url) async {
    if (url.isEmpty) return;
    try {
      final response = await _dio.head(url);
      final headers = response.headers.map;
      debugPrint(
        '[ClipsCDN] $url status=${response.statusCode} '
        'cache-control=${headers['cache-control']?.join(',')} '
        'etag=${headers['etag']?.join(',')} '
        'last-modified=${headers['last-modified']?.join(',')} '
        'accept-ranges=${headers['accept-ranges']?.join(',')} '
        'content-length=${headers['content-length']?.join(',')}',
      );

      if (headers['accept-ranges']?.contains('bytes') != true &&
          !ApiEndpoints.isHlsUrl(url)) {
        debugPrint(
          '[ClipsCDN] WARN: $url missing Accept-Ranges:bytes — '
          'range prefetch + disk cache still work via full GET fallback',
        );
      }
    } catch (e) {
      debugPrint('[ClipsCDN] inspect failed for $url: $e');
    }
  }
}
