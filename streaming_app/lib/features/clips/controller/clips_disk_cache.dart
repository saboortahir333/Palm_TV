import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'clips_cache_config.dart';

class ClipsCacheEntry {
  ClipsCacheEntry({
    required this.url,
    required this.file,
    required this.size,
    this.totalLength,
    required this.lastAccess,
  });

  final String url;
  final File file;
  int size;
  int? totalLength;
  DateTime lastAccess;
}

/// Segment-level disk cache shared by prefetch and playback proxy.
class ClipsDiskCache {
  ClipsDiskCache._({
    required Directory root,
    required Dio dio,
    required int maxDiskBytes,
  })  : _root = root,
        _dio = dio,
        _maxDiskBytes = maxDiskBytes;

  static ClipsDiskCache? _instance;

  @visibleForTesting
  static ClipsDiskCache createForTest({
    required Directory root,
    required Dio dio,
    int maxDiskBytes = ClipsCacheConfig.defaultMaxDiskBytes,
  }) {
    return ClipsDiskCache._(
      root: root,
      dio: dio,
      maxDiskBytes: maxDiskBytes,
    );
  }

  static Future<ClipsDiskCache> instance({
    int maxDiskBytes = ClipsCacheConfig.defaultMaxDiskBytes,
    Dio? dio,
  }) async {
    if (_instance != null) return _instance!;
    final dir = await getApplicationSupportDirectory();
    final root = Directory('${dir.path}/${ClipsCacheConfig.cacheDirName}');
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    _instance = ClipsDiskCache._(
      root: root,
      dio: dio ?? _defaultDio(),
      maxDiskBytes: maxDiskBytes,
    );
    await _instance!._loadIndex();
    return _instance!;
  }

  static Dio _defaultDio() => Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
          followRedirects: true,
          headers: const {
            'Accept': '*/*',
            'User-Agent': 'PalmTV/1.0',
          },
        ),
      );

  final Directory _root;
  final Dio _dio;
  final int _maxDiskBytes;
  final Map<String, ClipsCacheEntry> _entries = {};
  int _totalBytes = 0;
  bool _indexLoaded = false;

  int get totalBytes => _totalBytes;
  int get entryCount => _entries.length;

  String keyFor(String url) => sha256.convert(utf8.encode(url)).toString();

  bool hasLeadIn(String url, {int minBytes = ClipsCacheConfig.minLeadInBytes}) {
    final entry = _entries[keyFor(url)];
    return entry != null && entry.size >= minBytes;
  }

  int cachedBytes(String url) => _entries[keyFor(url)]?.size ?? 0;

  bool isComplete(String url) {
    final entry = _entries[keyFor(url)];
    if (entry == null || entry.totalLength == null) return false;
    return entry.size >= entry.totalLength!;
  }

  void touch(String url) {
    final entry = _entries[keyFor(url)];
    if (entry != null) {
      entry.lastAccess = DateTime.now();
    }
  }

  /// Fetch and persist [start..end] inclusive into the shared cache file.
  Future<void> prefetchRange(
    String url, {
    required int start,
    required int end,
  }) async {
    if (url.isEmpty || end < start) return;
    await _ensureRange(url, start, end);
    await _persistIndex();
  }

  /// Read cached bytes; returns null for uncached spans.
  Future<Uint8List?> readCachedRange(
    String url, {
    required int start,
    required int end,
  }) async {
    final entry = _entries[keyFor(url)];
    if (entry == null) return null;
    final availableEnd = entry.size - 1;
    if (availableEnd < start) return null;

    final readEnd = end.clamp(start, availableEnd);
    final length = readEnd - start + 1;
    final bytes = await entry.file.openRead(start, start + length).fold(
          BytesBuilder(),
          (builder, chunk) => builder..add(chunk),
        );
    entry.lastAccess = DateTime.now();
    return bytes.takeBytes();
  }

  /// Ensure range is cached, fetching missing bytes from origin.
  Future<Uint8List> readOrFetchRange(
    String url, {
    required int start,
    required int end,
  }) async {
    await _ensureRange(url, start, end);
    final cached = await readCachedRange(url, start: start, end: end);
    if (cached != null) return cached;
    throw StateError('Failed to cache range for $url');
  }

  Future<void> _ensureRange(String url, int start, int end) async {
    await _loadIndex();
    final entry = await _entryFor(url);
    if (entry.size > end) {
      entry.lastAccess = DateTime.now();
      return;
    }

    final fetchStart = entry.size > start ? entry.size : start;
    if (fetchStart > end) return;

    final response = await _dio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {'Range': 'bytes=$fetchStart-$end'},
        validateStatus: (status) =>
            status != null && (status == 200 || status == 206),
      ),
    );

    final bytes = Uint8List.fromList(response.data ?? const []);
    if (bytes.isEmpty) return;

    final rfc = _parseContentRange(response.headers.value('content-range'));
    if (rfc != null) {
      entry.totalLength = rfc.$2;
    } else {
      final contentLength = response.headers.value('content-length');
      if (contentLength != null) {
        final parsed = int.tryParse(contentLength);
        if (parsed != null && response.statusCode == 200) {
          entry.totalLength = parsed;
        }
      }
    }

    if (fetchStart == entry.size) {
      await entry.file.writeAsBytes(bytes, mode: FileMode.append);
      final added = bytes.length;
      _totalBytes += added;
      entry.size += added;
    } else {
      // Non-contiguous write — rewrite whole file (rare for our usage).
      final existing = entry.size > 0
          ? await entry.file.readAsBytes()
          : Uint8List(0);
      final merged = Uint8List(end + 1);
      merged.setRange(0, existing.length, existing);
      merged.setRange(fetchStart, fetchStart + bytes.length, bytes);
      await entry.file.writeAsBytes(merged);
      final grown = merged.length - entry.size;
      if (grown > 0) _totalBytes += grown;
      entry.size = merged.length;
    }

    entry.lastAccess = DateTime.now();
    await _evictIfNeeded();
  }

  Future<ClipsCacheEntry> _entryFor(String url) async {
    final id = keyFor(url);
    final existing = _entries[id];
    if (existing != null) return existing;

    final file = File('${_root.path}/$id.bin');
    if (!await file.exists()) {
      await file.create(recursive: true);
    }
    final length = await file.length();
    final entry = ClipsCacheEntry(
      url: url,
      file: file,
      size: length,
      lastAccess: DateTime.now(),
    );
    _entries[id] = entry;
    _totalBytes += length;
    return entry;
  }

  (int start, int total)? _parseContentRange(String? header) {
    if (header == null) return null;
    final match = RegExp(r'bytes (\d+)-(\d+)/(\d+|\*)').firstMatch(header);
    if (match == null) return null;
    final totalRaw = match.group(3);
    final total = totalRaw == '*' ? null : int.tryParse(totalRaw!);
    if (total == null) return null;
    return (int.parse(match.group(1)!), total);
  }

  Future<void> _evictIfNeeded() async {
    while (_totalBytes > _maxDiskBytes && _entries.isNotEmpty) {
      final oldest = _entries.values.reduce(
        (a, b) => a.lastAccess.isBefore(b.lastAccess) ? a : b,
      );
      final id = keyFor(oldest.url);
      _totalBytes -= oldest.size;
      _entries.remove(id);
      if (await oldest.file.exists()) {
        await oldest.file.delete();
      }
    }
  }

  Future<void> _loadIndex() async {
    if (_indexLoaded) return;
    _indexLoaded = true;
    final indexFile = File('${_root.path}/index.json');
    if (!await indexFile.exists()) {
      await _scanExistingFiles();
      return;
    }
    try {
      final raw = jsonDecode(await indexFile.readAsString()) as Map<String, dynamic>;
      for (final item in raw.values) {
        final map = Map<String, dynamic>.from(item as Map);
        final url = map['url'] as String;
        final id = keyFor(url);
        final file = File('${_root.path}/$id.bin');
        if (!await file.exists()) continue;
        final entry = ClipsCacheEntry(
          url: url,
          file: file,
          size: (map['size'] as num).toInt(),
          totalLength: map['totalLength'] as int?,
          lastAccess: DateTime.parse(map['lastAccess'] as String),
        );
        _entries[id] = entry;
        _totalBytes += entry.size;
      }
    } catch (e) {
      debugPrint('ClipsDiskCache index load failed: $e');
      await _scanExistingFiles();
    }
  }

  Future<void> _scanExistingFiles() async {
    await for (final entity in _root.list()) {
      if (entity is! File || !entity.path.endsWith('.bin')) continue;
      final size = await entity.length();
      _totalBytes += size;
    }
  }

  Future<void> _persistIndex() async {
    final indexFile = File('${_root.path}/index.json');
    final payload = <String, dynamic>{};
    for (final entry in _entries.values) {
      payload[keyFor(entry.url)] = {
        'url': entry.url,
        'size': entry.size,
        'totalLength': entry.totalLength,
        'lastAccess': entry.lastAccess.toIso8601String(),
      };
    }
    await indexFile.writeAsString(jsonEncode(payload));
  }
}
