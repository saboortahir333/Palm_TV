import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/constants/app_colors.dart';

class VideoCard extends StatefulWidget {
  final String title;
  final String? thumbnailUrl;
  final VoidCallback onTap;
  final double width;
  final double height;
  final String? duration;
  final bool isPlaying;
  final bool isNew;

  /// 0–1 watch progress for Netflix-style bottom bar on the thumbnail.
  final double? watchProgress;

  /// Small corner badge (e.g. SERIES / IN).
  final String? badgeLabel;

  const VideoCard({
    super.key,
    required this.title,
    this.thumbnailUrl,
    required this.onTap,
    this.width = 148,
    this.height = 210,
    this.duration,
    this.isPlaying = false,
    this.isNew = false,
    this.watchProgress,
    this.badgeLabel,
  });

  @override
  State<VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<VideoCard>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late AnimationController _scaleCtrl;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _scaleCtrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 150),
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _scaleCtrl, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _hovered = true);
        _scaleCtrl.forward();
      },
      onTapUp: (_) {
        setState(() => _hovered = false);
        _scaleCtrl.reverse();
        widget.onTap();
      },
      onTapCancel: () {
        setState(() => _hovered = false);
        _scaleCtrl.reverse();
      },
      child: AnimatedBuilder(
        animation: _scaleAnim,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnim.value,
          child: child,
        ),
        child: SizedBox(
          width: widget.width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Thumbnail card ──────────────────────────────────────────
              Container(
                width: widget.width,
                height: widget.height,
                decoration: BoxDecoration(
                  color: context.secondaryBg,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Thumbnail image
                      if (widget.thumbnailUrl != null)
                        CachedNetworkImage(
                          imageUrl: widget.thumbnailUrl!,
                          fit: BoxFit.cover,
                          memCacheWidth: (widget.width *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round()
                              .clamp(80, 800),
                          memCacheHeight: (widget.height *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round()
                              .clamp(80, 1200),
                          fadeInDuration: const Duration(milliseconds: 300),
                          placeholder: (_, _) => Container(
                            color: context.tertiaryBg,
                          ),
                          errorWidget: (_, _, _) => Container(
                            color: context.tertiaryBg,
                            child: Icon(
                              Icons.movie_rounded,
                              color: context.textTertiary,
                              size: 32,
                            ),
                          ),
                        )
                      else
                        Container(
                          color: context.tertiaryBg,
                          child: Icon(
                            Icons.video_library_rounded,
                            color: context.textTertiary,
                            size: 32,
                          ),
                        ),

                      // Bottom gradient for readability
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: widget.height * 0.45,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.75),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Play icon (shows on press)
                      if (_hovered)
                        Center(
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.9),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primaryAccent
                                      .withValues(alpha: 0.5),
                                  blurRadius: 16,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.black,
                              size: 28,
                            ),
                          ),
                        ),

                      // Duration badge
                      if (widget.duration != null)
                        Positioned(
                          bottom: 8,
                          right: 8,
                          child: Container(
                            padding: EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              widget.duration!,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),

                      // NEW badge
                      if (widget.isNew)
                        Positioned(
                          top: 8,
                          left: 0,
                          child: Container(
                            padding: EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primaryAccent,
                              borderRadius: BorderRadius.only(
                                topRight: Radius.circular(6),
                                bottomRight: Radius.circular(6),
                              ),
                            ),
                            child: Text(
                              'NEW',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ),

                      if (widget.badgeLabel != null &&
                          widget.badgeLabel!.trim().isNotEmpty)
                        Positioned(
                          top: widget.isNew ? 34 : 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              widget.badgeLabel!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ),

                      // Netflix-style continue-watching bar
                      if (widget.watchProgress != null &&
                          widget.watchProgress! > 0.02 &&
                          widget.watchProgress! < 0.95)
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
                                  widthFactor:
                                      widget.watchProgress!.clamp(0.02, 1.0),
                                  child: Container(
                                    color: AppColors.accentRed,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              SizedBox(height: 8),

              // ── Title ───────────────────────────────────────────────────
              Text(
                widget.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
