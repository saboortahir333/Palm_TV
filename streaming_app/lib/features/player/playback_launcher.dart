import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ads/ads_service.dart';
import '../../core/providers/watch_progress_provider.dart';
import '../../models/video_model.dart';
import 'presentation/resume_playback_dialog.dart';
import 'presentation/video_player_screen.dart';
import 'presentation/youtube_vod_screen.dart';

/// Opens the correct in-app player (HLS/MP4 or official YouTube embed).
Future<void> launchVideoPlayback(
  BuildContext context,
  WidgetRef ref, {
  required VideoModel video,
  int? seriesVideoId,
  int? episodeId,
  bool showInterstitial = true,
}) async {
  final historyVideoId =
      (seriesVideoId != null && seriesVideoId > 0) ? seriesVideoId : video.id;

  final ytId = video.youtubeVideoId;
  if (ytId != null && ytId.isNotEmpty) {
    Future<void> pushYoutube() async {
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => YoutubeVodScreen(
            title: video.title,
            videoId: ytId,
            description: video.description,
          ),
        ),
      );
    }

    if (showInterstitial) {
      AdsService.instance.showInterstitial(onDone: pushYoutube);
    } else {
      await pushYoutube();
    }
    return;
  }

  final progress = ref.read(watchProgressProvider.notifier).entryFor(
            historyVideoId,
            episodeId: episodeId,
          ) ??
      (episodeId == null
          ? ref.read(watchProgressProvider.notifier).bestForVideo(historyVideoId)
          : null);

  int? resumeSeconds;
  if (progress != null && progress.isResumable) {
    final choice = await showResumePlaybackDialog(
      context,
      title: video.title,
      progress: progress,
    );
    if (!context.mounted) return;
    if (choice == null) return; // cancelled
    if (choice) {
      resumeSeconds = progress.positionSeconds;
    } else {
      await ref.read(watchProgressProvider.notifier).clear(
            videoId: historyVideoId,
            episodeId: episodeId ?? progress.episodeId,
          );
      resumeSeconds = null;
    }
  }

  Future<void> pushPlayer() async {
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          video: video,
          resumeSeconds: resumeSeconds,
          seriesVideoId: seriesVideoId,
          episodeId: episodeId,
        ),
      ),
    );
  }

  if (showInterstitial) {
    AdsService.instance.showInterstitial(onDone: pushPlayer);
  } else {
    await pushPlayer();
  }
}

/// Convenience when you only have a [WatchProgressEntry] lookup key already.
bool hasResumableProgress(
  WidgetRef ref, {
  required int videoId,
  int? episodeId,
}) {
  final entry = episodeId != null && episodeId > 0
      ? ref.read(watchProgressProvider.notifier).entryFor(
            videoId,
            episodeId: episodeId,
          )
      : ref.read(watchProgressProvider.notifier).bestForVideo(videoId);
  return entry?.isResumable == true;
}
