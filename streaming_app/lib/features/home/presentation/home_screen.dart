import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../provider/home_feed_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../shared/widgets/banner_carousel.dart';
import '../../shared/widgets/video_card.dart';
import '../../shared/widgets/channel_tile.dart';
import '../../shared/widgets/horizontal_scroll_list.dart';
import '../../shared/widgets/no_content_placeholder.dart';
import '../../player/presentation/video_details_screen.dart';
import '../../player/live_playback_router.dart';
import '../../navigation/provider/nav_provider.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../notifications/provider/notifications_provider.dart';
import '../../ads/widgets/banner_ad_widget.dart';
import 'home_feed_state.dart';
import '../../../models/live_channel_model.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  int _selectedGenre = 0;
  /// null = All live categories.
  String? _selectedLiveCategory;

  final List<String> _genres = ['Shows', 'Movies', 'New & Hot'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(notificationInboxProvider).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final homeFeedAsync = ref.watch(homeFeedProvider);

    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          context.isLight ? Brightness.dark : Brightness.light,
      statusBarBrightness:
          context.isLight ? Brightness.light : Brightness.dark,
    ));

    return Scaffold(
      backgroundColor: context.primaryBg,
      appBar: _buildAppBar(),
      body: homeFeedAsync.when(
        data: (feedState) {
          if (feedState.featuredVideos.isEmpty &&
              feedState.categories.isEmpty &&
              feedState.liveChannels.isEmpty) {
            return NoContentPlaceholder(
              message: AppStrings.noContentAvailable,
              onRetry: () => ref.refresh(homeFeedProvider),
            );
          }
          return _buildBody(feedState);
        },
        loading: () => _buildLoadingShimmer(),
        error: (err, stack) => _buildError(err),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final unread = ref.watch(unreadNotificationCountProvider);
    final badgeLabel = unread > 99 ? '99+' : '$unread';

    return PreferredSize(
      preferredSize: Size.fromHeight(60),
      child: Container(
        color: context.primaryBg,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                // Logo
                SvgPicture.asset(
                  'assets/images/logo.svg',
                  height: 32,
                  colorFilter: ColorFilter.mode(AppColors.accentRed, BlendMode.srcIn),
                ),
                SizedBox(width: 12),
                Text(
                  'Home',
                  style: TextStyle(
                    color: context.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Spacer(),
                // Download icon → Downloads tab
                _AppBarIconButton(
                  icon: Icons.file_download_outlined,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    // Home=0, Clips=1, Search=2, Downloads=3, Profile=4
                    // MainApp animates the tab change via navIndexProvider.
                    ref.read(navIndexProvider.notifier).state = 3;
                  },
                ),
                SizedBox(width: 16),
                // Notification bell → Notifications page (not a bottom-nav tab)
                _AppBarIconButton(
                  icon: Icons.notifications_none_rounded,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const NotificationsScreen(),
                      ),
                    );
                  },
                  badge: unread > 0,
                  badgeText: unread > 0 ? badgeLabel : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(HomeFeedState feedState) {
    // Prefer real featured content so Play / My List can open the video
    final List<BannerItem> showcaseBanners = [
      ...feedState.featuredVideos.map<BannerItem>((video) => BannerItem(
            imageUrl: video.thumbnailPath ?? '',
            title: video.title,
            subtitle: video.description,
            video: video,
          )),
      ...feedState.banners.map<BannerItem>((b) => BannerItem(
            imageUrl: b.imageUrl,
            title: b.title,
            video: b.video,
          )),
    ];

    if (showcaseBanners.isEmpty) {
      showcaseBanners.addAll([
        BannerItem(
          imageUrl:
              'https://static.tvmaze.com/uploads/images/original_untouched/218/547436.jpg',
          title: 'House of the Dragon',
          subtitle: '2022 · Fantasy · HBO',
          genre: 'Fantasy',
        ),
      ]);
    }

    return RefreshIndicator(
      color: AppColors.primaryAccent,
      backgroundColor: context.secondaryBg,
      onRefresh: () => ref.refresh(homeFeedProvider.future),
      child: SingleChildScrollView(
        controller: _scrollController,
        physics: BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Cinematic banner (full-bleed hero) ───────────────────────
            BannerCarousel(
              banners: showcaseBanners,
              onPlay: (banner) {
                final video = banner.video;
                if (video == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Video not available')),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => VideoDetailsScreen(video: video),
                  ),
                );
              },
              onMyList: (banner) async {
                final video = banner.video;
                if (video == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Add a video to use My List')),
                  );
                  return;
                }
                try {
                  await ref.read(mediaServiceProvider).toggleFavorite(
                        videoId: video.id,
                      );
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Updated My List')),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Could not update My List')),
                  );
                }
              },
            ),

            const SizedBox(height: 12),
            const Center(child: BannerAdWidget()),
            const SizedBox(height: 16),

            // ── Genre Filter Chips ────────────────────────────────────────
            SizedBox(
              height: 36,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: BouncingScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: 16),
                itemCount: _genres.length,
                itemBuilder: (context, index) {
                  final selected = _selectedGenre == index;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedGenre = index),
                    child: Container(
                      margin: EdgeInsets.only(right: 8),
                      padding: EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primaryAccent
                            : context.secondaryBg.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected
                              ? AppColors.primaryAccent
                              : context.textTertiary.withValues(alpha: 0.35),
                          width: 1,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          _genres[index],
                          style: TextStyle(
                            color: selected
                                ? Colors.white
                                : context.textPrimary.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            SizedBox(height: 24),

            // ── Live TV (client-requested Home placement) ─────────────────
            if (feedState.liveChannels.isNotEmpty)
              _buildLiveTvSection(context, feedState.liveChannels),

            if (feedState.liveChannels.isNotEmpty) const SizedBox(height: 24),

            // ── Featured Videos ───────────────────────────────────────────
            if (feedState.featuredVideos.isNotEmpty) ...[  
              HorizontalScrollList(
                title: AppStrings.featuredVideos,
                children: feedState.featuredVideos
                    .map<Widget>(
                      (video) => VideoCard(
                        title: video.title,
                        thumbnailUrl: video.thumbnailPath,
                        isNew: true,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) =>
                                  VideoDetailsScreen(video: video),
                            ),
                          );
                        },
                        duration: video.duration != null
                            ? '${(video.duration! ~/ 60).toString().padLeft(2, '0')}:${(video.duration! % 60).toString().padLeft(2, '0')}'
                            : null,
                      ),
                    )
                    .toList(),
              ),
              SizedBox(height: 24),
            ],

            // ── Category Sections ─────────────────────────────────────────
            ...feedState.categories.map<Widget>((category) {
              if (category.videos.isEmpty) return SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HorizontalScrollList(
                    title: category.name,
                    children: category.videos
                        .map<Widget>(
                          (video) => VideoCard(
                            title: video.title,
                            thumbnailUrl: video.thumbnailPath,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) =>
                                      VideoDetailsScreen(video: video),
                                ),
                              );
                            },
                            duration: video.duration != null
                                ? '${(video.duration! ~/ 60).toString().padLeft(2, '0')}:${(video.duration! % 60).toString().padLeft(2, '0')}'
                                : null,
                          ),
                        )
                        .toList(),
                  ),
                  SizedBox(height: 24),
                ],
              );
            }),



            // Bottom padding for nav bar
            SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  /// Typed Live TV strip — must not run under a `dynamic` feedState or
  /// `.where` / `.any` closures become `(dynamic) => dynamic` and crash.
  Widget _buildLiveTvSection(
    BuildContext context,
    List<LiveChannelModel> channels,
  ) {
    final categorySet = <String>{};
    for (final channel in channels) {
      final cat = channel.category.trim();
      if (cat.isNotEmpty) {
        categorySet.add(cat);
      }
    }
    final liveCats = categorySet.toList()..sort();

    final selected = _selectedLiveCategory;
    final List<LiveChannelModel> visible;
    if (selected == null) {
      visible = channels;
    } else {
      final needle = selected.toLowerCase();
      visible = <LiveChannelModel>[
        for (final channel in channels)
          if (channel.category.trim().toLowerCase() == needle) channel,
      ];
    }

    var hasProgram = false;
    for (final channel in visible) {
      final program = channel.currentProgram;
      if (program != null && program.isNotEmpty) {
        hasProgram = true;
        break;
      }
    }

    final tiles = <Widget>[
      for (final channel in visible)
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: ChannelTile(
            channelName: channel.name,
            channelSlug: channel.slug,
            logoUrl: channel.logoPath,
            currentProgram: channel.currentProgram,
            onTap: () => openLiveChannel(context, ref, channel),
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (liveCats.length > 1) ...[
          SizedBox(
            height: 36,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: liveCats.length + 1,
              itemBuilder: (context, index) {
                final label = index == 0 ? 'All' : liveCats[index - 1];
                final isSelected = index == 0
                    ? _selectedLiveCategory == null
                    : _selectedLiveCategory == liveCats[index - 1];
                return GestureDetector(
                  onTap: () => setState(() {
                    _selectedLiveCategory =
                        index == 0 ? null : liveCats[index - 1];
                  }),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.errorRed
                          : context.secondaryBg.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.errorRed
                            : context.textTertiary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : context.textPrimary.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (tiles.isNotEmpty)
          HorizontalScrollList(
            title: 'Live TV',
            listHeight: 120 + 8 + 36 + (hasProgram ? 18 : 0) + 20,
            itemExtentHint: 132,
            children: tiles,
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'No channels in this category.',
              style: TextStyle(color: context.textSecondary),
            ),
          ),
      ],
    );
  }

  Widget _buildLoadingShimmer() {
    return SingleChildScrollView(
      physics: NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          SizedBox(height: 8),
          // Banner shimmer — full-bleed cinematic height
          _ShimmerBox(height: 320, borderRadius: 0),
          SizedBox(height: 16),
          // Chips shimmer
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: NeverScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: List.generate(
                5,
                (i) => Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: _ShimmerBox(
                      width: 70, height: 36, borderRadius: 20),
                ),
              ),
            ),
          ),
          SizedBox(height: 24),
          // Cards shimmer
          Padding(
            padding: EdgeInsets.only(left: 16, bottom: 12),
            child: _ShimmerBox(width: 140, height: 20, borderRadius: 6),
          ),
          SizedBox(
            height: 230,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 16),
              itemCount: 5,
              itemBuilder: (_, i) => Padding(
                padding: EdgeInsets.only(right: 12),
                child: _ShimmerBox(width: 148, height: 210, borderRadius: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(Object err) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.errorRed.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.wifi_off_rounded,
                  color: AppColors.errorRed, size: 40),
            ),
            SizedBox(height: 24),
            Text(
              'Connection Error',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: context.textPrimary,
              ),
            ),
            SizedBox(height: 8),
            Text(
              err.toString(),
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: context.textSecondary, fontSize: 14),
            ),
            SizedBox(height: 32),
            GestureDetector(
              onTap: () => ref.refresh(homeFeedProvider),
              child: Container(
                padding: EdgeInsets.symmetric(
                    horizontal: 32, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primaryAccent,
                      AppColors.secondaryAccent
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryAccent.withValues(alpha: 0.4),
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    )
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded,
                        color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      AppStrings.tryAgain,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── AppBar Icon Button ─────────────────────────────────────────────────────────
class _AppBarIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool badge;
  final String? badgeText;

  const _AppBarIconButton({
    required this.icon,
    required this.onTap,
    this.badge = false,
    this.badgeText,
  });

  @override
  State<_AppBarIconButton> createState() => _AppBarIconButtonState();
}

class _AppBarIconButtonState extends State<_AppBarIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.86 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: Container(
          color: Colors.transparent,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: Icon(widget.icon, color: context.textPrimary, size: 28),
              ),
              if (widget.badge)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.accentRed,
                      shape: widget.badgeText != null
                          ? BoxShape.rectangle
                          : BoxShape.circle,
                      borderRadius: widget.badgeText != null
                          ? BorderRadius.circular(10)
                          : null,
                    ),
                    constraints: BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Center(
                      child: Text(
                        widget.badgeText ?? '',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}



// ── Shimmer Box ────────────────────────────────────────────────────────────────
class _ShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const _ShimmerBox({
    this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 1100),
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
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          gradient: LinearGradient(
            colors: [
              context.secondaryBg,
              Color.lerp(
                  context.secondaryBg, context.tertiaryBg, _anim.value)!,
              context.secondaryBg,
            ],
          ),
        ),
      ),
    );
  }
}
