import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palm_tv/features/clips/controller/clips_disk_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ClipsDiskCache', () {
    late Directory tempDir;
    late ClipsDiskCache cache;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('clips_cache_test');
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter({
        'https://example.com/clip.mp4':
            Uint8List.fromList(List<int>.generate(2048, (i) => i % 256)),
      });
      cache = ClipsDiskCache.createForTest(
        root: tempDir,
        dio: dio,
        maxDiskBytes: 1024 * 1024,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('prefetchRange stores bytes retrievable on second read', () async {
      const url = 'https://example.com/clip.mp4';

      await cache.prefetchRange(url, start: 0, end: 1023);
      expect(cache.hasLeadIn(url, minBytes: 512), isTrue);

      final read = await cache.readCachedRange(url, start: 0, end: 511);
      expect(read, isNotNull);
      expect(read!.length, 512);
    });
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._payloads);

  final Map<String, Uint8List> _payloads;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    final bytes = _payloads[url] ?? Uint8List(0);
    final range = options.headers['Range'] as String?;
    if (range != null) {
      final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range);
      final start = int.parse(match!.group(1)!);
      final end = int.parse(match.group(2)!);
      final slice = bytes.sublist(start, end + 1);
      return ResponseBody.fromBytes(
        slice,
        206,
        headers: {
          'content-range': [ 'bytes $start-$end/${bytes.length}' ],
        },
      );
    }
    return ResponseBody.fromBytes(bytes, 200);
  }
}
