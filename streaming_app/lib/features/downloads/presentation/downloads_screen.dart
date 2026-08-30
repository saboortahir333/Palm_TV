import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:palm_tv/core/constants/theme_extension.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/providers/watch_progress_provider.dart';
import '../../../core/services/download_service.dart';
import '../../../models/video_model.dart';
import '../../ads/widgets/banner_ad_widget.dart';
import '../../player/playback_launcher.dart';
import '../domain/download_model.dart';
import '../provider/downloads_provider.dart';
import 'download_controls.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(downloadsProvider);
    final completed = downloads
        .where((d) => d.status == DownloadStatus.completed)
        .toList();
    final inProgress = downloads
        .where((d) => d.status != DownloadStatus.completed)
        .toList();
    final visible = [...inProgress, ...completed];

    return Scaffold(
      backgroundColor: context.primaryBg,
      appBar: AppBar(
        backgroundColor: context.primaryBg,
        elevation: 0,
        title: Text(
          'Downloads',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: context.textPrimary,
          ),
        ),
      ),
      body: Column(
        children: [
          const Center(child: BannerAdWidget()),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(downloadsProvider.notifier).refresh(),
              child: visible.isEmpty
                  ? ListView(
                      // Always scrollable so the library can be pulled down for a
                      // refresh even when this device has nothing downloaded yet.
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                            height: MediaQuery.of(context).size.height * 0.25),
                        Icon(
                          Icons.download_rounded,
                          size: 80,
                          color: context.textTertiary.withValues(alpha: 0.3),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No downloads yet',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: context.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Movies and TV shows that you\ndownload will appear here\nand play offline.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: context.textTertiary,
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 120),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        return _DownloadItemTile(download: visible[index]);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadItemTile extends ConsumerWidget {
  final DownloadModel download;

  const _DownloadItemTile({required this.download});

  Future<void> _playVideo(BuildContext context, WidgetRef ref) async {
    if (download.status != DownloadStatus.completed) return;

    final ok = await DownloadService.localFileIsPlayable(download.localPath);
    if (!context.mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Offline file missing. Please download again.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final video = VideoModel(
      id: download.videoId,
      title: download.title,
      description: download.description ?? '',
      videoType: 'vod',
      videoUrl: DownloadService.filePlayUri(download.localPath),
      duration: download.duration,
      isFeatured: false,
      isActive: true,
      streams: const [],
    );

    await launchVideoPlayback(
      context,
      ref,
      video: video,
      showInterstitial: false,
    );
  }

  Future<void> _retryDownload(BuildContext context, WidgetRef ref) async {
    final error = await ref.read(downloadsProvider.notifier).startDownload(
          videoId: download.videoId,
          title: download.title,
          description: download.description,
          thumbnailUrl: download.thumbnailUrl,
          duration: download.duration,
          networkUrl: download.networkUrl,
        );

    if (error == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isCompleted = download.status == DownloadStatus.completed;
    final bool isDownloading = download.status == DownloadStatus.downloading;
    final bool isPaused = download.status == DownloadStatus.paused;
    final bool isActive = isDownloading || isPaused;
    ref.watch(watchProgressProvider);
    final watchFraction = ref
        .read(watchProgressProvider.notifier)
        .progressFractionFor(download.videoId);

    return InkWell(
      onTap: isCompleted ? () => _playVideo(context, ref) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                children: [
                  Container(
                    width: 140,
                    height: 80,
                    color: Colors.grey[900],
                    child: download.thumbnailUrl != null
                        ? CachedNetworkImage(
                            imageUrl: download.thumbnailUrl!,
                            fit: BoxFit.cover,
                            errorWidget: (context, url, error) =>
                                const Icon(Icons.movie, color: Colors.white54),
                          )
                        : const Icon(Icons.movie, color: Colors.white54),
                  ),
                  if (isCompleted)
                    Positioned.fill(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  if (isCompleted &&
                      watchFraction > 0.02 &&
                      watchFraction < 0.95)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SizedBox(
                        height: 3,
                        child: Stack(
                          children: [
                            Container(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                            FractionallySizedBox(
                              widthFactor: watchFraction.clamp(0.02, 1.0),
                              child: Container(color: AppColors.accentRed),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    download.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: context.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (isActive)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LinearProgressIndicator(
                          value: download.progress > 0
                              ? download.progress.clamp(0.0, 1.0)
                              : null,
                          backgroundColor: Colors.grey[800],
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isPaused
                                ? AppColors.warningOrange
                                : AppColors.primaryAccent,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isPaused
                              ? 'Paused ${(download.progress * 100).toInt()}%'
                              : 'Downloading... ${(download.progress * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 12,
                            color: isPaused
                                ? AppColors.warningOrange
                                : AppColors.primaryAccent,
                          ),
                        ),
                      ],
                    )
                  else if (download.status == DownloadStatus.error)
                    const Text(
                      'Not available offline — tap retry to download again',
                      style: TextStyle(fontSize: 12, color: Colors.red),
                    )
                  else
                    Text(
                      'Available offline${download.duration != null ? ' • ${download.duration! ~/ 60}m' : ''}',
                      style: TextStyle(fontSize: 12, color: context.textTertiary),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isActive)
              DownloadControlButtons(download: download, compact: true)
            else if (isCompleted || download.status == DownloadStatus.error)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (download.status == DownloadStatus.error)
                    IconButton(
                      tooltip: 'Download again',
                      icon: Icon(
                        Icons.refresh_rounded,
                        color: context.textSecondary,
                      ),
                      onPressed: () => _retryDownload(context, ref),
                    ),
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline,
                      color: context.textSecondary,
                    ),
                    onPressed: () {
                      ref
                          .read(downloadsProvider.notifier)
                          .deleteDownload(download.videoId);
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
