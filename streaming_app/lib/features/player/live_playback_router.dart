import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ads/ads_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/live_channel_service.dart';
import '../../../models/live_channel_model.dart';
import '../../../models/video_model.dart';
import '../home/provider/home_feed_provider.dart';
import 'presentation/video_player_screen.dart';
import 'presentation/youtube_live_screen.dart';

/// Routes a live channel to the correct player:
/// - HLS → [VideoPlayerScreen] (media_kit + Netflix-style live chrome)
/// - YouTube → [YoutubeLiveScreen] (in-app InAppWebView embed — stays in Palm TV)
///
/// Listing rows never carry playable URLs — always fetch the playback descriptor.
Future<void> openLiveChannel(
  BuildContext context,
  WidgetRef ref,
  LiveChannelModel listing,
) async {
  await _openLiveBySlug(
    context,
    ref.read(liveChannelServiceProvider),
    listing.slug,
  );
}

/// Deep-link / push entry that only has a slug (or channel id resolved to slug).
Future<void> openLiveChannelBySlug(
  BuildContext context,
  ApiClient client,
  String slug,
) async {
  if (slug.trim().isEmpty) return;
  await _openLiveBySlug(context, LiveChannelService(client), slug.trim());
}

Future<void> _openLiveBySlug(
  BuildContext context,
  LiveChannelService service,
  String slug,
) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(
      child: CircularProgressIndicator(color: AppColors.accentRed),
    ),
  );

  try {
    final result = await service.getChannelBySlug(slug);

    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // dismiss loader

    final channel = result.channel;
    final playback = result.playback;

    if (channel.requiresSubscription || playback == null) {
      _showMessage(
        context,
        channel.requiresSubscription
            ? 'This live channel requires a premium subscription.'
            : 'This channel is temporarily unavailable.',
      );
      return;
    }

    if (playback.isYoutube) {
      final videoId = playback.videoId;
      if (videoId == null || videoId.isEmpty) {
        _showMessage(context, 'No playable YouTube broadcast for this channel.');
        return;
      }
      await AdsService.instance.showInterstitial(
        onDone: () async {
          if (!context.mounted) return;
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => YoutubeLiveScreen(
                channel: channel,
                videoId: videoId,
              ),
            ),
          );
        },
      );
      return;
    }

    final url = playback.url;
    final playable = playback.playableUrls;
    if (playable.isEmpty && (url == null || url.isEmpty)) {
      _showMessage(context, 'No playable stream URL for this channel.');
      return;
    }

    final primary = playable.isNotEmpty ? playable.first : url!;

    final liveVideo = VideoModel(
      id: channel.id,
      categoryId: 0,
      title: channel.name,
      description: channel.description ?? '',
      thumbnailPath: channel.logoPath,
      videoType: 'live',
      videoUrl: primary,
      duration: null,
      isFeatured: channel.isFeatured,
      isActive: channel.isActive,
      streams: const [],
    );

    await AdsService.instance.showInterstitial(
      onDone: () async {
        if (!context.mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => VideoPlayerScreen(
              video: liveVideo,
              isLive: true,
              liveChannel: channel,
              liveFallbackUrls:
                  playable.length > 1 ? playable.sublist(1) : const [],
              suggestedMaxHeight: playback.suggestedMaxHeight,
            ),
          ),
        );
      },
    );
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // dismiss loader
      _showMessage(context, 'Unable to open this live channel. Please try again.');
    }
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: AppColors.errorRed,
    ),
  );
}
