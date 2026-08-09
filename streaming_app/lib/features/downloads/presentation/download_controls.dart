import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../models/stream_model.dart';
import '../domain/download_model.dart';
import '../provider/downloads_provider.dart';

/// Compact pause / resume / cancel controls with animated press feedback.
class DownloadControlButtons extends ConsumerWidget {
  final DownloadModel download;
  final bool compact;

  const DownloadControlButtons({
    super.key,
    required this.download,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDownloading = download.status == DownloadStatus.downloading;
    final isPaused = download.status == DownloadStatus.paused;
    if (!isDownloading && !isPaused) return const SizedBox.shrink();

    final gap = compact ? 6.0 : 8.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _GlowActionButton(
          compact: compact,
          tooltip: isPaused ? 'Resume' : 'Pause',
          icon: isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
          color: AppColors.primaryAccent,
          onTap: () {
            final notifier = ref.read(downloadsProvider.notifier);
            if (isPaused) {
              notifier.resumeDownload(download.videoId);
            } else {
              notifier.pauseDownload(download.videoId);
            }
          },
        ),
        SizedBox(width: gap),
        _GlowActionButton(
          compact: compact,
          tooltip: 'Cancel',
          icon: Icons.close_rounded,
          color: const Color(0xFFF43F5E),
          onTap: () =>
              ref.read(downloadsProvider.notifier).cancelDownload(download.videoId),
        ),
      ],
    );
  }
}

class _GlowActionButton extends StatefulWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String tooltip;
  final bool compact;

  const _GlowActionButton({
    required this.icon,
    required this.color,
    required this.onTap,
    required this.tooltip,
    required this.compact,
  });

  @override
  State<_GlowActionButton> createState() => _GlowActionButtonState();
}

class _GlowActionButtonState extends State<_GlowActionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    _scale = Tween<double>(begin: 1.0, end: 0.88).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.compact ? 34.0 : 40.0;
    final iconSize = widget.compact ? 18.0 : 22.0;

    return Tooltip(
      message: widget.tooltip,
      child: GestureDetector(
        onTapDown: (_) => _controller.forward(),
        onTapUp: (_) {
          _controller.reverse();
          widget.onTap();
        },
        onTapCancel: () => _controller.reverse(),
        child: ScaleTransition(
          scale: _scale,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: 0.18),
              border: Border.all(
                color: widget.color.withValues(alpha: 0.65),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.35),
                  blurRadius: 10,
                  spreadRadius: 0.5,
                ),
              ],
            ),
            child: Icon(widget.icon, color: widget.color, size: iconSize),
          ),
        ),
      ),
    );
  }
}

/// Full-width movie download button used on video details.
class VideoDetailsDownloadBar extends ConsumerWidget {
  final int videoId;
  final String title;
  final String? description;
  final String? thumbnailUrl;
  final int? duration;
  final String networkUrl;
  final List<StreamModel> streams;
  final Color backgroundColor;

  const VideoDetailsDownloadBar({
    super.key,
    required this.videoId,
    required this.title,
    this.description,
    this.thumbnailUrl,
    this.duration,
    required this.networkUrl,
    this.streams = const [],
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(downloadsProvider);
    final download = downloads.firstWhere(
      (d) => d.videoId == videoId,
      orElse: () => DownloadModel(
        videoId: -1,
        title: '',
        networkUrl: '',
        localPath: '',
      ),
    );

    final isDownloading = download.status == DownloadStatus.downloading;
    final isPaused = download.status == DownloadStatus.paused;
    final isActive = isDownloading || isPaused;
    final isCompleted = download.status == DownloadStatus.completed;
    final isError = download.status == DownloadStatus.error;
    final percent = (download.progress.clamp(0.0, 1.0) * 100).round();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      height: isActive ? 56 : 48,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: isActive || isCompleted
              ? null
              : () {
                  ref
                      .read(downloadsProvider.notifier)
                      .startDownload(
                        videoId: videoId,
                        title: title,
                        description: description,
                        thumbnailUrl: thumbnailUrl,
                        duration: duration,
                        networkUrl: networkUrl,
                        streams: streams,
                      )
                      .then((err) {
                    if (!context.mounted || err == null) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(err),
                        backgroundColor: Colors.red,
                      ),
                    );
                  });
                },
          child: Ink(
            decoration: BoxDecoration(
              color: isCompleted
                  ? AppColors.primaryAccent.withValues(alpha: 0.18)
                  : backgroundColor,
              borderRadius: BorderRadius.circular(8),
              border: isCompleted || isActive
                  ? Border.all(
                      color: isPaused
                          ? AppColors.warningOrange.withValues(alpha: 0.7)
                          : AppColors.primaryAccent.withValues(alpha: 0.55),
                      width: 1,
                    )
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isActive)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        widthFactor: download.progress.clamp(0.02, 1.0),
                        heightFactor: 1,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isPaused
                                  ? [
                                      AppColors.warningOrange
                                          .withValues(alpha: 0.55),
                                      AppColors.warningOrange
                                          .withValues(alpha: 0.25),
                                    ]
                                  : [
                                      AppColors.primaryAccent,
                                      AppColors.primaryAccent
                                          .withValues(alpha: 0.55),
                                    ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (isActive)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: download.progress > 0
                            ? download.progress.clamp(0.0, 1.0)
                            : null,
                        minHeight: 3,
                        backgroundColor: Colors.transparent,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isPaused
                              ? AppColors.warningOrange
                              : const Color(0xFFE9D5FF),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            mainAxisAlignment: isActive
                                ? MainAxisAlignment.start
                                : MainAxisAlignment.center,
                            children: [
                              Icon(
                                isCompleted
                                    ? Icons.check_rounded
                                    : isPaused
                                        ? Icons.pause_circle_filled_rounded
                                        : isDownloading
                                            ? Icons.downloading_rounded
                                            : isError
                                                ? Icons.refresh_rounded
                                                : Icons.download_rounded,
                                size: 26,
                                color: isCompleted
                                    ? AppColors.primaryAccent
                                    : Colors.white,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  isDownloading
                                      ? 'Downloading $percent%'
                                      : isPaused
                                          ? 'Paused $percent%'
                                          : isCompleted
                                              ? 'Downloaded'
                                              : isError
                                                  ? 'Retry Download'
                                                  : 'Download',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: isCompleted
                                        ? AppColors.primaryAccent
                                        : Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          DownloadControlButtons(download: download),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Episode row download control (icon → progress + pause/cancel).
class EpisodeDownloadButton extends ConsumerWidget {
  final int episodeId;
  final String title;
  final String? description;
  final String? thumbnailUrl;
  final int? duration;
  final String networkUrl;

  const EpisodeDownloadButton({
    super.key,
    required this.episodeId,
    required this.title,
    this.description,
    this.thumbnailUrl,
    this.duration,
    required this.networkUrl,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(downloadsProvider);
    final download = downloads.firstWhere(
      (d) => d.videoId == episodeId,
      orElse: () => DownloadModel(
        videoId: -1,
        title: '',
        networkUrl: '',
        localPath: '',
      ),
    );

    if (download.status == DownloadStatus.downloading ||
        download.status == DownloadStatus.paused) {
      final isPaused = download.status == DownloadStatus.paused;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: download.progress > 0
                      ? download.progress.clamp(0.0, 1.0)
                      : null,
                  strokeWidth: 2.4,
                  color: isPaused
                      ? AppColors.warningOrange
                      : AppColors.primaryAccent,
                  backgroundColor: Colors.white24,
                ),
                Text(
                  '${(download.progress * 100).round()}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          DownloadControlButtons(download: download, compact: true),
        ],
      );
    }

    if (download.status == DownloadStatus.completed) {
      return const IconButton(
        icon: Icon(Icons.check_circle, color: Colors.blue, size: 26),
        onPressed: null,
      );
    }

    return IconButton(
      icon: Icon(
        download.status == DownloadStatus.error
            ? Icons.refresh_rounded
            : Icons.download_rounded,
        color: Colors.white,
        size: 26,
      ),
      onPressed: () async {
        final err = await ref.read(downloadsProvider.notifier).startDownload(
              videoId: episodeId,
              title: title,
              description: description,
              thumbnailUrl: thumbnailUrl,
              duration: duration,
              networkUrl: networkUrl,
            );
        if (!context.mounted) return;
        if (err != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: Colors.red),
          );
        }
      },
    );
  }
}
