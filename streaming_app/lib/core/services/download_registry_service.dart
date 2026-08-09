import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../constants/api_endpoints.dart';
import '../network/api_client.dart';

/// One title in the account's server-side download library.
class DownloadRegistryEntry {
  const DownloadRegistryEntry({
    required this.videoId,
    required this.title,
    required this.networkUrl,
    this.description,
    this.thumbnailUrl,
    this.duration,
  });

  final int videoId;
  final String title;
  final String networkUrl;
  final String? description;
  final String? thumbnailUrl;
  final int? duration;

  static DownloadRegistryEntry? fromApi(Map<String, dynamic> row) {
    final videoId = int.tryParse('${row['video_id']}') ?? 0;
    if (videoId <= 0) return null;

    final video = row['video'];
    if (video is! Map) return null;

    final source = video['playable_url'] ?? video['video_url'];

    return DownloadRegistryEntry(
      videoId: videoId,
      title: (video['title'] ?? '').toString(),
      // buildMediaUrl, not absolutizeMediaUrl: it applies the same
      // normalization the player uses, so a retry on this device resolves
      // to the identical rendition ladder and quality selection still works.
      networkUrl: ApiEndpoints.buildMediaUrl(source?.toString()),
      description: video['description']?.toString(),
      thumbnailUrl: ApiEndpoints.buildImageUrl(
        video['thumbnail_path']?.toString(),
      ),
      duration: int.tryParse('${video['duration']}'),
    );
  }
}

/// Talks to the account's downloads registry. The media bytes never travel
/// through here — only the record of which titles the user has taken offline,
/// so their library survives a reinstall and appears on their other devices.
///
/// Every call reports plain success or failure rather than throwing: being
/// offline is the normal case for this feature and must never surface an error.
class DownloadRegistryService {
  DownloadRegistryService({Dio? dio}) : _dio = dio ?? ApiClient.instance.dio;

  final Dio _dio;

  static const String _path = 'v1/downloads';

  /// Null means the registry could not be reached — callers must treat that as
  /// "unknown", never as "the user has no downloads".
  Future<List<DownloadRegistryEntry>?> fetch() async {
    try {
      final response = await _dio.get(_path);
      final data = response.data;
      if (data is! Map || data['data'] is! List) return null;

      final entries = <DownloadRegistryEntry>[];
      for (final row in data['data'] as List) {
        if (row is! Map) continue;
        final entry = DownloadRegistryEntry.fromApi(
          Map<String, dynamic>.from(row),
        );
        if (entry != null) entries.add(entry);
      }
      return entries;
    } catch (e) {
      debugPrint('Downloads registry: fetch unavailable ($e)');
      return null;
    }
  }

  Future<bool> register(int videoId) async {
    try {
      final response = await _dio.post(_path, data: {'video_id': videoId});
      return response.statusCode == 200 || response.statusCode == 201;
    } on DioException catch (e) {
      // 4xx is a verdict, not a connectivity problem: retrying cannot help, so
      // let the caller drop the item from the queue.
      final status = e.response?.statusCode ?? 0;
      if (status >= 400 && status < 500) {
        debugPrint('Downloads registry: register rejected ($status)');
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unregister(int videoId) async {
    try {
      await _dio.delete('$_path/$videoId');
      return true;
    } on DioException catch (e) {
      final status = e.response?.statusCode ?? 0;
      if (status >= 400 && status < 500) return true;
      return false;
    } catch (_) {
      return false;
    }
  }
}
