import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../provider/nav_provider.dart';
import '../../home/presentation/home_screen.dart';
import '../../clips/presentation/clips_screen.dart';
import '../../search/presentation/search_screen.dart';
import '../../downloads/presentation/downloads_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../../core/ads/ads_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/providers/subscription_provider.dart';

/// Kept as [ConsumerWidget] so hot reload stays stable after type changes.
class MainApp extends ConsumerWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Warm subscription billing + entitlement cache on app shell start.
    ref.watch(subscriptionProvider);
    return const _MainShell();
  }
}

class _MainShell extends ConsumerStatefulWidget {
  const _MainShell();

  @override
  ConsumerState<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<_MainShell>
    with WidgetsBindingObserver {
  /// 1 = moving to a higher tab index (content enters from right)
  double _direction = 1;
  bool _didShowInitialAppOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_didShowInitialAppOpen) return;
      _didShowInitialAppOpen = true;
      AdsService.instance.showAppOpenIfAvailable();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AdsService.instance.showAppOpenIfAvailable();
    }
  }

  Widget _screenFor(int index) {
    switch (index) {
      case 0:
        return const HomeScreen();
      case 1:
        return const ClipsScreen();
      case 2:
        return const SearchScreen();
      case 3:
        return const DownloadsScreen();
      case 4:
        return const ProfileScreen();
      default:
        return const HomeScreen();
    }
  }

  void _goToTab(int index) {
    final current = ref.read(navIndexProvider);
    if (index == current) return;
    HapticFeedback.selectionClick();
    ref.read(navIndexProvider.notifier).state = index;
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(navIndexProvider);

    ref.listen<int>(navIndexProvider, (previous, next) {
      if (previous == null || previous == next) return;
      setState(() => _direction = next > previous ? 1.0 : -1.0);
    });

    final navItems = [
      _NavItem(icon: Icons.home_rounded, outlinedIcon: Icons.home_outlined, label: AppStrings.navHome),
      _NavItem(icon: Icons.movie_creation_rounded, outlinedIcon: Icons.movie_creation_outlined, label: AppStrings.navClips),
      _NavItem(icon: Icons.search_rounded, outlinedIcon: Icons.search_outlined, label: AppStrings.navSearch),
      _NavItem(icon: Icons.download_rounded, outlinedIcon: Icons.download_outlined, label: 'Downloads'),
      _NavItem(icon: Icons.person_rounded, outlinedIcon: Icons.person_outline_rounded, label: AppStrings.navProfile),
    ];

    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        reverseDuration: const Duration(milliseconds: 360),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ...previousChildren,
              if (currentChild != null) currentChild,
            ],
          );
        },
        transitionBuilder: (child, animation) {
          final slideIn = Tween<Offset>(
            begin: Offset(_direction * 0.22, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ));

          final scale = Tween<double>(begin: 0.96, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          );

          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: slideIn,
              child: ScaleTransition(
                scale: scale,
                alignment: Alignment.center,
                child: child,
              ),
            ),
          );
        },
        child: KeyedSubtree(
          key: ValueKey<int>(selectedIndex),
          child: _screenFor(selectedIndex),
        ),
      ),
      bottomNavigationBar: _GlassmorphicNavBar(
        selectedIndex: selectedIndex,
        items: navItems,
        onTap: _goToTab,
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData outlinedIcon;
  final String label;
  const _NavItem({
    required this.icon,
    required this.outlinedIcon,
    required this.label,
  });
}

/// Floating, frosted-glass pill nav bar with a sliding highlight —
/// mirrors the recent Netflix bottom-nav redesign.
class _GlassmorphicNavBar extends StatefulWidget {
  final int selectedIndex;
  final List<_NavItem> items;
  final ValueChanged<int> onTap;

  const _GlassmorphicNavBar({
    required this.selectedIndex,
    required this.items,
    required this.onTap,
  });

  @override
  State<_GlassmorphicNavBar> createState() => _GlassmorphicNavBarState();
}

class _GlassmorphicNavBarState extends State<_GlassmorphicNavBar>
    with SingleTickerProviderStateMixin {
  static const double _radius = 30;

  late final AnimationController _glowController;

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final itemCount = widget.items.length;
    final selectedIndex = widget.selectedIndex;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: AnimatedBuilder(
          animation: _glowController,
          builder: (context, child) {
            final t = _glowController.value;
            final pulse = 0.5 + 0.5 * math.sin(t * math.pi);

            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_radius),
                boxShadow: [
                  // Soft purplish shade — strongest toward the top-left rim
                  BoxShadow(
                    color: AppColors.primaryAccent.withValues(
                      alpha: 0.22 + pulse * 0.14,
                    ),
                    blurRadius: 16 + pulse * 6,
                    spreadRadius: -1,
                    offset: const Offset(-2, -3),
                  ),
                  BoxShadow(
                    color: const Color(0xFFA78BFA).withValues(
                      alpha: 0.12 + pulse * 0.08,
                    ),
                    blurRadius: 26,
                    spreadRadius: 0,
                    offset: const Offset(0, 2),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 28,
                    spreadRadius: -4,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: CustomPaint(
                foregroundPainter: _NavBarPurpleEdgePainter(
                  progress: t,
                  radius: _radius,
                ),
                child: child,
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_radius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: Container(
                height: 64,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_radius),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primaryAccent.withValues(alpha: 0.10),
                      Colors.white.withValues(alpha: 0.08),
                      Colors.black.withValues(alpha: 0.44),
                    ],
                    stops: const [0.0, 0.35, 1.0],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 0.5,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(
                        itemCount > 1
                            ? -1 + (2 * selectedIndex) / (itemCount - 1)
                            : 0,
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / itemCount,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: AppColors.primaryAccent.withValues(
                                  alpha: 0.22,
                                ),
                                width: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: widget.items.asMap().entries.map((entry) {
                        final i = entry.key;
                        final item = entry.value;
                        return Expanded(
                          child: _NavBarItem(
                            item: item,
                            isSelected: selectedIndex == i,
                            onTap: () => widget.onTap(i),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Neon purple rim that peaks on the top-left curve and gently drifts.
class _NavBarPurpleEdgePainter extends CustomPainter {
  final double progress;
  final double radius;

  const _NavBarPurpleEdgePainter({
    required this.progress,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.8),
      Radius.circular(radius - 0.8),
    );

    // Bias the bright arc toward the top-left; drift slightly over time.
    final rotation = -2.35 + progress * 0.55;

    final shader = SweepGradient(
      transform: GradientRotation(rotation),
      colors: [
        const Color(0xFF8B5CF6).withValues(alpha: 0.0),
        const Color(0xFFE9D5FF).withValues(alpha: 0.95),
        const Color(0xFFC4B5FD).withValues(alpha: 0.90),
        AppColors.primaryAccent.withValues(alpha: 0.75),
        const Color(0xFF7C3AED).withValues(alpha: 0.35),
        const Color(0xFF8B5CF6).withValues(alpha: 0.0),
        const Color(0xFF8B5CF6).withValues(alpha: 0.0),
      ],
      stops: const [0.0, 0.05, 0.12, 0.22, 0.34, 0.48, 1.0],
    ).createShader(rect);

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.8
      ..shader = shader
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawRRect(rrect, glowPaint);

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = shader
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(rrect, linePaint);
  }

  @override
  bool shouldRepaint(covariant _NavBarPurpleEdgePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.radius != radius;
  }
}

class _NavBarItem extends StatelessWidget {
  final _NavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavBarItem({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = Colors.white;
    final inactiveColor = Colors.white.withValues(alpha: 0.55);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: isSelected ? 1.08 : 1.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            child: TweenAnimationBuilder<Color?>(
              duration: const Duration(milliseconds: 260),
              tween: ColorTween(
                begin: inactiveColor,
                end: isSelected ? activeColor : inactiveColor,
              ),
              builder: (context, color, _) {
                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Icon(
                    isSelected ? item.icon : item.outlinedIcon,
                    key: ValueKey<bool>(isSelected),
                    color: color,
                    size: 23,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              letterSpacing: 0.1,
              color: isSelected ? activeColor : inactiveColor,
            ),
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
