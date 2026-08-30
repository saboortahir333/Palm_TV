import 'package:palm_tv/core/constants/theme_extension.dart';
import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/live_channel_model.dart';
import '../../../models/video_model.dart';

class BannerItem {
  final String imageUrl;
  final String? title;
  final String? subtitle;
  final String? genre;
  final String? link;
  final VideoModel? video;
  final LiveChannelModel? liveChannel;

  BannerItem({
    required this.imageUrl,
    this.title,
    this.subtitle,
    this.genre,
    this.link,
    this.video,
    this.liveChannel,
  });

  bool get isLive => liveChannel != null;
}

class BannerCarousel extends StatefulWidget {
  final List<BannerItem> banners;
  final Duration autoScrollDuration;
  final VoidCallback? onBannerTap;
  final void Function(BannerItem banner)? onPlay;
  final void Function(BannerItem banner)? onMyList;

  const BannerCarousel({
    super.key,
    required this.banners,
    this.autoScrollDuration = const Duration(seconds: 4),
    this.onBannerTap,
    this.onPlay,
    this.onMyList,
  });

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  int _currentIndex = 0;
  Timer? _autoScrollTimer;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 1.0);
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
    _startAutoScroll();
  }

  void _startAutoScroll() {
    _autoScrollTimer?.cancel();
    if (widget.banners.isEmpty) return;
    _autoScrollTimer = Timer.periodic(widget.autoScrollDuration, (_) {
      if (!mounted) return;
      final next = (_currentIndex + 1) % widget.banners.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 700),
        curve: Curves.fastOutSlowIn,
      );
    });
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _pageController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.banners.isEmpty) return const SizedBox.shrink();

    final screenH = MediaQuery.sizeOf(context).height;
    // Cinematic hero ~40–45% of screen, matching Palm TV mock
    final bannerHeight = (screenH * 0.42).clamp(280.0, 360.0);

    return SizedBox(
      height: bannerHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _pageController,
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
              _fadeController.reset();
              _fadeController.forward();
            },
            itemCount: widget.banners.length,
            itemBuilder: (context, index) {
              final banner = widget.banners[index];
              return _BannerSlide(
                banner: banner,
                onTap: widget.onBannerTap,
                onPlay: widget.onPlay,
                onMyList: widget.onMyList,
                fadeAnimation: _fadeAnimation,
                isActive: index == _currentIndex,
              );
            },
          ),
          // Soft page indicators overlaid on the fade
          Positioned(
            left: 0,
            right: 0,
            bottom: 10,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.banners.length, (index) {
                final isActive = _currentIndex == index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeInOut,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: isActive ? 22 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerSlide extends StatelessWidget {
  final BannerItem banner;
  final VoidCallback? onTap;
  final void Function(BannerItem banner)? onPlay;
  final void Function(BannerItem banner)? onMyList;
  final Animation<double> fadeAnimation;
  final bool isActive;

  const _BannerSlide({
    required this.banner,
    this.onTap,
    this.onPlay,
    this.onMyList,
    required this.fadeAnimation,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Full-bleed cinematic image
          CachedNetworkImage(
            imageUrl: banner.imageUrl,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            memCacheWidth: (MediaQuery.sizeOf(context).width *
                    MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(320, 1600),
            memCacheHeight: (520 * MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(200, 1400),
            fadeInDuration: const Duration(milliseconds: 400),
            placeholder: (_, _) => const _ShimmerPlaceholder(),
            errorWidget: (_, _, _) => Container(
              color: context.secondaryBg,
              child: Center(
                child: Icon(
                  Icons.movie_rounded,
                  color: context.textTertiary,
                  size: 48,
                ),
              ),
            ),
          ),

          // Top vignette for status / app bar readability
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.18, 0.45, 0.72, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ),

          // Title + actions — middle-left / bottom-left like the mock
          Positioned(
            left: 20,
            right: 20,
            bottom: 28,
            child: FadeTransition(
              opacity: fadeAnimation,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (banner.isLive) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'LIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  _CinematicTitle(
                    title: banner.title ?? 'Featured',
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      _BannerButton(
                        icon: Icons.play_arrow_rounded,
                        label: 'Play',
                        isPrimary: true,
                        onTap: () {
                          if (onPlay != null) {
                            onPlay!(banner);
                          } else {
                            onTap?.call();
                          }
                        },
                      ),
                      const SizedBox(width: 10),
                      _BannerButton(
                        icon: Icons.add_rounded,
                        label: 'My List',
                        isPrimary: false,
                        onTap: () => onMyList?.call(banner),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Stacked title treatment: short lead word on a small line,
/// remaining words in large bold caps (e.g. THE / LAST FRONTIER).
class _CinematicTitle extends StatelessWidget {
  final String title;

  const _CinematicTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    final cleaned = title.trim();
    if (cleaned.isEmpty) return const SizedBox.shrink();

    final parts = cleaned.split(RegExp(r'\s+'));
    final String lead;
    final String rest;

    if (parts.length == 1) {
      lead = '';
      rest = parts.first;
    } else if (parts.first.length <= 4) {
      lead = parts.first;
      rest = parts.sublist(1).join(' ');
    } else {
      // Split roughly in half for longer multi-word titles
      final mid = (parts.length / 2).floor().clamp(1, parts.length - 1);
      lead = parts.take(mid).join(' ');
      rest = parts.skip(mid).join(' ');
    }

    final shadow = [
      Shadow(
        offset: const Offset(0, 2),
        blurRadius: 8,
        color: Colors.black.withValues(alpha: 0.65),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lead.isNotEmpty)
          Text(
            lead.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.95),
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 2.4,
              height: 1.2,
              shadows: shadow,
            ),
          ),
        if (lead.isNotEmpty) const SizedBox(height: 2),
        Text(
          rest.toUpperCase(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: lead.isEmpty ? 32 : 34,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.6,
            height: 1.05,
            shadows: shadow,
          ),
        ),
      ],
    );
  }
}

class _BannerButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isPrimary;
  final VoidCallback? onTap;

  const _BannerButton({
    required this.icon,
    required this.label,
    required this.isPrimary,
    this.onTap,
  });

  @override
  State<_BannerButton> createState() => _BannerButtonState();
}

class _BannerButtonState extends State<_BannerButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final child = AnimatedScale(
      scale: _pressed ? 0.94 : 1.0,
      duration: const Duration(milliseconds: 100),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: widget.isPrimary
              ? Colors.white
              : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(28),
          border: widget.isPrimary
              ? null
              : Border.all(
                  color: Colors.white.withValues(alpha: 0.18),
                  width: 1,
                ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.icon,
              size: 22,
              color: widget.isPrimary ? Colors.black : Colors.white,
            ),
            const SizedBox(width: 6),
            Text(
              widget.label,
              style: TextStyle(
                color: widget.isPrimary ? Colors.black : Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap?.call();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: widget.isPrimary
          ? child
          : ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: child,
              ),
            ),
    );
  }
}

class _ShimmerPlaceholder extends StatefulWidget {
  const _ShimmerPlaceholder();

  @override
  State<_ShimmerPlaceholder> createState() => _ShimmerPlaceholderState();
}

class _ShimmerPlaceholderState extends State<_ShimmerPlaceholder>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, _) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              context.secondaryBg,
              Color.lerp(context.secondaryBg, context.tertiaryBg, _anim.value)!,
              context.secondaryBg,
            ],
          ),
        ),
      ),
    );
  }
}
