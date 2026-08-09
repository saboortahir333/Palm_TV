import 'package:dio/dio.dart';

import '../network/api_client.dart';
import '../constants/api_endpoints.dart';
import '../../models/live_channel_model.dart';

/// Live TV API client. Reuses [ApiClient] — does not invent a second HTTP stack.
class LiveChannelService {
  final ApiClient _client;

  LiveChannelService(this._client);

  /// Featured + listing rows for the Home "Live TV" section.
  Future<List<LiveChannelModel>> getHomeLiveChannels() async {
    final response = await _client.dio.get(ApiEndpoints.liveHome);
    _assertSuccess(response);
    final data = response.data['data'] as Map<String, dynamic>? ?? {};
    final featured = (data['featured_channels'] as List? ?? []);
    if (featured.isNotEmpty) {
      return featured
          .map((c) => LiveChannelModel.fromJson(c as Map<String, dynamic>))
          .toList();
    }
    return (data['channels'] as List? ?? [])
        .map((c) => LiveChannelModel.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  Future<List<LiveChannelModel>> getChannels({String? category}) async {
    final response = await _client.dio.get(
      ApiEndpoints.liveChannels,
      queryParameters: {
        if (category != null && category.isNotEmpty) 'category': category,
      },
    );
    _assertSuccess(response);
    final data = response.data['data'] as Map<String, dynamic>? ?? {};
    return (data['channels'] as List? ?? [])
        .map((c) => LiveChannelModel.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  /// Detail + playback descriptor. Listing rows never include playable URLs.
  Future<({LiveChannelModel channel, LivePlaybackDescriptor? playback})>
      getChannelBySlug(String slug) async {
    final response =
        await _client.dio.get(ApiEndpoints.liveChannelDetail(slug));
    _assertSuccess(response);
    final data = response.data['data'] as Map<String, dynamic>? ?? {};
    final channel = LiveChannelModel.fromJson(
      data['channel'] as Map<String, dynamic>? ?? {},
    );
    final rawPlayback = data['playback'];
    final playback = rawPlayback is Map<String, dynamic>
        ? LivePlaybackDescriptor.fromJson(rawPlayback)
        : null;
    return (channel: channel, playback: playback);
  }

  void _assertSuccess(Response response) {
    if (response.data['success'] != true) {
      throw Exception(
        response.data['message']?.toString() ?? 'Live TV request failed',
      );
    }
  }
}
