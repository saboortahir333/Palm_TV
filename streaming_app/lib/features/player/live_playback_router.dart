import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ads/ads_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/live_channel_service.dart';
import '../../../core/subscription/subscription_access.dart';
import '../../../models/live_channel_model.dart';
import '../home/provider/home_feed_provider.dart';
import 'presentation/live_tv_player_screen.dart';

/// Routes a live channel to the ABR live player ([LiveTvPlayerScreen]).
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
      if (channel.requiresSubscription) {
        await showPremiumRequiredSheet(
          context,
          message:
              'This live channel requires a Palm TV subscription.',
        );
      } else {
        _showMessage(
          context,
          'This channel is temporarily unavailable.',
        );
      }
      return;
    }

    if (playback.isYoutube) {
      _showMessage(
        context,
        'This live channel is no longer available. Please choose another channel.',
      );
      return;
    }

    final url = playback.url;
    final playable = playback.playableUrls;
    if (playable.isEmpty &&
        (url == null || url.isEmpty) &&
        playback.abrManifests.isEmpty) {
      _showMessage(context, 'No playable stream URL for this channel.');
      return;
    }

    await AdsService.instance.showInterstitial(
      onDone: () async {
        if (!context.mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => LiveTvPlayerScreen(
              channel: channel,
              playback: playback,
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
