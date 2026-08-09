import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:palm_tv/core/constants/theme_extension.dart';

import '../../../core/constants/app_colors.dart';

/// Bundled fallbacks so Live tiles still show real marks if a CDN URL fails.
const Map<String, String> kBundledChannelLogos = {
  'afrovibes-tv': 'assets/images/channel_logos/afrovibes.png',
  'red-bull-tv': 'assets/images/channel_logos/red_bull_tv.webp',
  'bloomberg-live': 'assets/images/channel_logos/bloomberg.png',
  'cna-live': 'assets/images/channel_logos/cna.png',
  'moomin-cartoons-live': 'assets/images/channel_logos/moomin.jpg',
  'peewees-playhouse-live': 'assets/images/channel_logos/peewee.jpg',
  'sofia-the-first-live': 'assets/images/channel_logos/sofia.jpg',
};

class ChannelTile extends StatelessWidget {
  final String channelName;
  final String? logoUrl;
  final String? channelSlug;
  final String? currentProgram;
  final VoidCallback onTap;
  final double size;

  const ChannelTile({
    super.key,
    required this.channelName,
    this.logoUrl,
    this.channelSlug,
    this.currentProgram,
    required this.onTap,
    this.size = 120,
  });

  String? get _bundledAsset {
    final slug = channelSlug?.trim();
    if (slug == null || slug.isEmpty) return null;
    return kBundledChannelLogos[slug];
  }

  bool get _hasNetworkLogo => logoUrl != null && logoUrl!.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final bundled = _bundledAsset;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  context.secondaryBg,
                  context.tertiaryBg,
                ],
              ),
              border: Border.all(
                color: context.borderDark.withValues(alpha: 0.85),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: 0.10),
                          Colors.white.withValues(alpha: 0.04),
                        ],
                      ),
                    ),
                  ),
                  if (bundled != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                      child: Image.asset(
                        bundled,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => _networkOrPlaceholder(context),
                      ),
                    )
                  else
                    _networkOrPlaceholder(context),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: size * 0.34,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.35),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.errorRed,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.errorRed.withValues(alpha: 0.45),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: Colors.white, size: 5),
                          SizedBox(width: 4),
                          Text(
                            'LIVE',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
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
          const SizedBox(height: 8),
          SizedBox(
            width: size,
            child: Text(
              channelName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (currentProgram != null) ...[
            const SizedBox(height: 4),
            SizedBox(
              width: size,
              child: Text(
                currentProgram!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.textTertiary,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _networkOrPlaceholder(BuildContext context) {
    if (!_hasNetworkLogo) {
      return _LogoPlaceholder(color: context.textTertiary);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: CachedNetworkImage(
        imageUrl: logoUrl!.trim(),
        fit: BoxFit.contain,
        fadeInDuration: const Duration(milliseconds: 280),
        memCacheWidth: (size * MediaQuery.devicePixelRatioOf(context) * 1.5)
            .round()
            .clamp(96, 512),
        placeholder: (_, _) =>
            _LogoPlaceholder(color: context.textTertiary),
        errorWidget: (_, _, _) =>
            _LogoPlaceholder(color: context.textTertiary),
      ),
    );
  }
}

class _LogoPlaceholder extends StatelessWidget {
  final Color color;

  const _LogoPlaceholder({required this.color});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(Icons.tv_rounded, color: color, size: 34),
    );
  }
}
