import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palm_tv/core/ads/ads_service.dart';
import 'package:palm_tv/core/constants/app_colors.dart';
import 'package:palm_tv/core/constants/app_strings.dart';
import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:palm_tv/core/models/video_quality_preference.dart';
import 'package:palm_tv/core/providers/auth_provider.dart';
import 'package:palm_tv/core/providers/subscription_provider.dart';
import 'package:palm_tv/core/providers/theme_provider.dart';
import 'package:palm_tv/core/providers/user_data_provider.dart';
import 'package:palm_tv/core/providers/video_quality_provider.dart';
import 'package:palm_tv/features/ads/widgets/banner_ad_widget.dart';
import 'package:palm_tv/features/auth/presentation/login_screen.dart';
import 'package:palm_tv/features/player/live_playback_router.dart';
import 'package:palm_tv/features/player/presentation/video_details_screen.dart';
import 'package:palm_tv/features/shared/widgets/channel_tile.dart';
import 'package:palm_tv/core/subscription/subscription_access.dart';
import 'package:palm_tv/features/subscription/presentation/subscription_screen.dart';
import 'package:palm_tv/models/live_channel_model.dart';
import 'package:palm_tv/models/video_model.dart';
import 'package:palm_tv/models/watch_history_model.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(userDataProvider.notifier).fetchUserData();
    });
  }

  Future<void> _handleLogout() async {
    // Show a loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: CircularProgressIndicator(color: AppColors.primaryAccent),
      ),
    );

    await ref.read(authProvider.notifier).logout();
    
    if (!mounted) return;
    Navigator.of(context).pop(); // dismiss dialog

    // Redirect to login since we are logged out
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    final userName = user?['name'] ?? 'User';
    final userEmail = user?['email'] ?? 'No email available';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          AppStrings.navProfile,
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              context.primaryBg,
              context.secondaryBg,
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              children: [
                const Center(child: BannerAdWidget()),
                // User profile card
                Container(
                  margin: EdgeInsets.all(16),
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [context.secondaryBg, context.tertiaryBg],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: context.borderDark),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 20,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [AppColors.primaryAccent, AppColors.secondaryAccent],
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: context.primaryBg,
                          child: Text(
                            userName[0].toUpperCase(),
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primaryAccent,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 16),
                      Text(
                        userName,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: context.textPrimary,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        userEmail,
                        style: TextStyle(
                          color: context.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                      SizedBox(height: 16),
                      Consumer(
                        builder: (context, ref, _) {
                          final sub = ref.watch(subscriptionProvider);
                          final label = sub.entitlement.badgeLabel;
                          final active = sub.entitlement.isActive;
                          return Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: (active
                                      ? AppColors.primaryAccent
                                      : context.textTertiary)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: (active
                                        ? AppColors.primaryAccent
                                        : context.textTertiary)
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  active
                                      ? Icons.star_rounded
                                      : Icons.lock_outline_rounded,
                                  color: active
                                      ? AppColors.primaryAccent
                                      : context.textTertiary,
                                  size: 16,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  label,
                                  style: TextStyle(
                                    color: active
                                        ? AppColors.primaryAccent
                                        : context.textSecondary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                // Settings sections
                _buildSectionTitle(AppStrings.settings),

                _buildSettingTile(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Subscription',
                  subtitle: ref.watch(subscriptionProvider).entitlement.isActive
                      ? ref.watch(subscriptionProvider).entitlement.badgeLabel
                      : 'Unlock 1080p & ad-free Live TV',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const SubscriptionScreen(),
                      ),
                    );
                  },
                ),

                // Dark mode toggle
                _buildSettingTile(
                  icon: Icons.dark_mode_rounded,
                  title: AppStrings.darkMode,
                  trailing: Switch(
                    value: ref.watch(themeProvider) == ThemeMode.dark || 
                           (ref.watch(themeProvider) == ThemeMode.system && 
                            Theme.of(context).brightness == Brightness.dark),
                    onChanged: (value) {
                      ref.read(themeProvider.notifier).setThemeMode(
                        value ? ThemeMode.dark : ThemeMode.light,
                      );
                    },
                    activeThumbColor: AppColors.primaryAccent,
                  ),
                ),

                // Quality preference — persisted and applied to all playback
                _buildSettingTile(
                  icon: Icons.hd_rounded,
                  title: AppStrings.qualityPreference,
                  subtitle: ref.watch(effectiveVideoQualityProvider).label,
                  onTap: () => _showQualityPicker(context),
                ),

                _buildSettingTile(
                  icon: Icons.ondemand_video_rounded,
                  title: 'Watch a short ad',
                  subtitle: 'Supports Palm TV',
                  onTap: () {
                    AdsService.instance.showRewarded(
                      onReward: (_) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Thanks for supporting Palm TV!'),
                          ),
                        );
                      },
                    );
                  },
                ),

                // Favorites
                _buildSectionTitle(AppStrings.myFavorites),
                _buildFavoritesSection(),

                // Watch history — simple text list only
                _buildSectionTitle(AppStrings.watchHistory),
                _buildWatchHistorySection(),

                // Logout button
                Padding(
                  padding: EdgeInsets.all(24),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _handleLogout,
                      icon: Icon(Icons.logout_rounded, color: Colors.white),
                      label: Text(
                        AppStrings.logout,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 1.2,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.errorRed.withValues(alpha: 0.8),
                        padding: EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ),

                SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showQualityPicker(BuildContext context) async {
    final current = ref.read(videoQualityProvider);
    final maxCap = ref.read(subscriptionProvider).maxHeightCap;
    final isSubscribed = ref.read(subscriptionProvider).isSubscribed;
    final entitlement = ref.read(subscriptionProvider).entitlement;
    final planQuality = entitlement.maxQuality;
    final planName = entitlement.planName;

    final selected = await showModalBottomSheet<VideoQualityPreference>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.secondaryBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.7;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                  child: Text(
                    AppStrings.qualityPreference,
                    style: TextStyle(
                      color: context.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: Text(
                    isSubscribed
                        ? 'Your plan allows up to $planQuality. '
                            'VOD Auto uses the highest available rung within that cap.'
                        : 'Free accounts are capped at 480p. Subscribe for 720p / 1080p.',
                    style: TextStyle(
                      color: context.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: VideoQualityPreference.selectable.length,
                    itemBuilder: (_, index) {
                      final q = VideoQualityPreference.selectable[index];
                      return SubscriptionQualityTile(
                        quality: q,
                        maxHeightCap: maxCap,
                        planMaxQuality: planQuality,
                        planName: planName,
                        isSelected: q == current,
                        onSelectUnlocked: () => Navigator.of(sheetContext).pop(q),
                        onLockedTap: () {
                          Navigator.of(sheetContext).pop();
                          showQualityUpgradeDialog(
                            context,
                            requestedQuality: q,
                            planMaxQuality: planQuality,
                            planName: planName,
                          );
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );

    if (selected == null || !mounted) return;
    if (qualityExceedsPlan(selected, maxCap)) return;
    await ref.read(videoQualityProvider.notifier).setQuality(selected);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text('Quality set to ${selected.label}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildSectionTitle(String title, {Widget? trailing}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: context.textPrimary,
                letterSpacing: 0.5,
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.primaryAccent.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppColors.primaryAccent, size: 20),
      ),
      title: Text(title, style: TextStyle(color: context.textPrimary, fontWeight: FontWeight.w500)),
      subtitle: subtitle != null ? Text(subtitle, style: TextStyle(color: context.textSecondary)) : null,
      trailing: trailing ?? Icon(Icons.chevron_right_rounded, color: context.textSecondary),
      onTap: onTap,
      contentPadding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
    );
  }

  Widget _buildFavoritesSection() {
    final userData = ref.watch(userDataProvider);
    
    if (userData.isLoading) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Center(child: CircularProgressIndicator(color: AppColors.primaryAccent)),
      );
    }

    if (userData.favorites.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: EdgeInsets.all(24),
          width: double.infinity,
          decoration: BoxDecoration(
            color: context.secondaryBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.borderDark),
          ),
          child: Column(
            children: [
              Icon(
                Icons.favorite_rounded,
                color: AppColors.primaryAccent.withValues(alpha: 0.5),
                size: 48,
              ),
              SizedBox(height: 12),
              Text(
                'No favorites yet',
                style: TextStyle(
                  color: context.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 160,
      child: ListView.builder(
        padding: EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: userData.favorites.length,
        itemBuilder: (context, index) {
          final item = userData.favorites[index];
          if (item is! Map) return const SizedBox.shrink();

          final liveRaw = item['live_channel'];
          if (liveRaw is Map) {
            final channel = LiveChannelModel.fromJson(
              Map<String, dynamic>.from(liveRaw),
            );
            return Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ChannelTile(
                channelName: channel.name,
                channelSlug: channel.slug,
                logoUrl: channel.logoPath,
                currentProgram: channel.currentProgram,
                size: 120,
                onTap: () => openLiveChannel(context, ref, channel),
              ),
            );
          }

          final video = item['video'];
          if (video == null) return const SizedBox.shrink();
          final videoModel = VideoModel.fromJson(
            Map<String, dynamic>.from(video as Map),
          );

          return GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => VideoDetailsScreen(video: videoModel),
                ),
              );
            },
            child: Container(
              width: 120,
              margin: EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                image: DecorationImage(
                  image: (videoModel.thumbnailPath != null &&
                          videoModel.thumbnailPath!.isNotEmpty)
                      ? NetworkImage(videoModel.thumbnailPath!) as ImageProvider
                      : AssetImage('assets/images/logo.png'),
                  fit: BoxFit.cover,
                ),
              ),
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.9),
                      Colors.transparent
                    ],
                  ),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(12),
                    bottomRight: Radius.circular(12),
                  ),
                ),
                width: double.infinity,
                child: Text(
                  videoModel.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildWatchHistorySection() {
    final userData = ref.watch(userDataProvider);

    if (userData.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primaryAccent),
        ),
      );
    }

    if (userData.watchHistory.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: EdgeInsets.all(20),
          width: double.infinity,
          decoration: BoxDecoration(
            color: context.secondaryBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.borderDark),
          ),
          child: Row(
            children: [
              Icon(
                Icons.history_rounded,
                color: AppColors.secondaryAccent.withValues(alpha: 0.6),
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'No watch history yet',
                  style: TextStyle(
                    color: context.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final items = userData.watchHistory
        .whereType<Map>()
        .map((e) {
          try {
            return WatchHistoryItem.fromJson(Map<String, dynamic>.from(e));
          } catch (_) {
            return null;
          }
        })
        .whereType<WatchHistoryItem>()
        .where((e) => e.video != null)
        .toList();

    if (items.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: EdgeInsets.all(20),
          width: double.infinity,
          decoration: BoxDecoration(
            color: context.secondaryBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.borderDark),
          ),
          child: Row(
            children: [
              Icon(
                Icons.history_rounded,
                color: AppColors.secondaryAccent.withValues(alpha: 0.6),
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'No watch history in the last 24 hours',
                  style: TextStyle(
                    color: context.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Plain text list only — no thumbnails / posters / image widgets
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(
          color: context.secondaryBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.borderDark),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              _WatchHistoryRow(item: items[i]),
              if (i < items.length - 1)
                Divider(height: 1, color: context.borderDark, indent: 16, endIndent: 16),
            ],
          ],
        ),
      ),
    );
  }
}

/// Text-only watch history row: title, progress bar + label, and relative time.
/// Deliberately has no thumbnail/poster — matches the plain-list requirement.
class _WatchHistoryRow extends StatelessWidget {
  final WatchHistoryItem item;

  const _WatchHistoryRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final video = item.video!;
    final progress = item.progressFraction;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => VideoDetailsScreen(video: video),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.play_circle_outline_rounded,
                size: 20,
                color: AppColors.secondaryAccent.withValues(alpha: 0.9),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            video.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          item.relativeTimeLabel,
                          style: TextStyle(
                            color: context.textTertiary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: progress > 0 ? progress : null,
                              minHeight: 4,
                              backgroundColor: context.borderDark,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                progress >= 0.95
                                    ? AppColors.successGreen
                                    : AppColors.secondaryAccent,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          item.progressLabel,
                          style: TextStyle(
                            color: context.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: context.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
