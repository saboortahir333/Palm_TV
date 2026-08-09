import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palm_tv/core/constants/theme_extension.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../models/app_notification.dart';
import '../../ads/widgets/banner_ad_widget.dart';
import '../../player/live_playback_router.dart';
import '../provider/notifications_provider.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(notificationInboxProvider).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final inbox = ref.watch(notificationInboxProvider);
    final items = inbox.items;
    final unread = inbox.unreadCount;

    return Scaffold(
      backgroundColor: context.primaryBg,
      appBar: AppBar(
        backgroundColor: context.primaryBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: context.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Notifications',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: context.textPrimary,
          ),
        ),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                ref.read(notificationInboxProvider).markAllAsRead();
              },
              child: Text(
                'Mark all read',
                style: TextStyle(
                  color: AppColors.primaryAccent,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          if (items.isNotEmpty)
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, color: context.textPrimary),
              color: context.secondaryBg,
              onSelected: (value) async {
                if (value == 'clear') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: context.secondaryBg,
                      title: Text(
                        'Clear all?',
                        style: TextStyle(color: context.textPrimary),
                      ),
                      content: Text(
                        'This removes every notification from your inbox.',
                        style: TextStyle(color: context.textSecondary),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text(
                            'Cancel',
                            style: TextStyle(color: context.textSecondary),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text(
                            'Clear',
                            style: TextStyle(color: AppColors.accentRed),
                          ),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await ref.read(notificationInboxProvider).clearAll();
                  }
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'clear',
                  child: Text(
                    'Clear all',
                    style: TextStyle(color: context.textPrimary),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          const Center(child: BannerAdWidget()),
          Expanded(
            child: !inbox.isReady
                ? Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryAccent,
                    ),
                  )
                : items.isEmpty
                    ? _EmptyState()
                    : RefreshIndicator(
                        color: AppColors.primaryAccent,
                        backgroundColor: context.secondaryBg,
                        onRefresh: () =>
                            ref.read(notificationInboxProvider).refresh(),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return Dismissible(
                              key: ValueKey(item.id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                decoration: BoxDecoration(
                                  color: AppColors.accentRed
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.accentRed,
                                ),
                              ),
                              onDismissed: (_) {
                                ref
                                    .read(notificationInboxProvider)
                                    .remove(item.id);
                              },
                              child: _NotificationTile(
                                notification: item,
                                onTap: () async {
                                  HapticFeedback.selectionClick();
                                  ref
                                      .read(notificationInboxProvider)
                                      .markAsRead(item.id);

                                  final slug = item.channelSlug;
                                  if (item.type == AppNotification.typeLive ||
                                      (slug != null && slug.isNotEmpty) ||
                                      (item.channelId != null &&
                                          item.channelId!.isNotEmpty)) {
                                    if (slug != null && slug.isNotEmpty) {
                                      await openLiveChannelBySlug(
                                        context,
                                        ref.read(apiClientProvider),
                                        slug,
                                      );
                                      return;
                                    }
                                  }

                                  if (item.videoId != null &&
                                      item.videoId!.isNotEmpty) {
                                    // Existing video deep-link path is handled via push;
                                    // inbox keeps mark-as-read for video rows.
                                  }
                                },
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: context.secondaryBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.notifications_none_rounded,
                size: 42,
                color: context.textTertiary.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'You\'re all caught up',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'New shows, downloads, and activity updates will show up here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: context.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;

  const _NotificationTile({
    required this.notification,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final meta = _metaFor(notification.type);
    final unread = !notification.isRead;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            color: unread
                ? AppColors.primaryAccent.withValues(
                    alpha: context.isLight ? 0.08 : 0.14,
                  )
                : context.secondaryBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: unread
                  ? AppColors.primaryAccent.withValues(alpha: 0.28)
                  : context.borderDark.withValues(alpha: 0.55),
              width: 1,
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: meta.color.withValues(
                    alpha: context.isLight ? 0.14 : 0.22,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(meta.icon, color: meta.color, size: 22),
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
                            notification.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w600,
                              color: context.textPrimary,
                            ),
                          ),
                        ),
                        if (unread)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 8),
                            decoration: const BoxDecoration(
                              color: AppColors.accentRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notification.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatTime(notification.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: context.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static _TypeMeta _metaFor(String type) {
    switch (type) {
      case AppNotification.typeNewContent:
        return const _TypeMeta(Icons.movie_creation_rounded, AppColors.primaryAccent);
      case AppNotification.typePromo:
        return const _TypeMeta(Icons.local_offer_rounded, Color(0xFFF59E0B));
      case AppNotification.typeLive:
        return const _TypeMeta(Icons.sensors_rounded, AppColors.accentRed);
      case AppNotification.typeDownload:
        return const _TypeMeta(Icons.download_rounded, AppColors.secondaryAccent);
      default:
        return const _TypeMeta(Icons.notifications_rounded, AppColors.accentBlue);
    }
  }

  static String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    final day = time.day.toString().padLeft(2, '0');
    final month = time.month.toString().padLeft(2, '0');
    return '$day/$month/${time.year}';
  }
}

class _TypeMeta {
  final IconData icon;
  final Color color;
  const _TypeMeta(this.icon, this.color);
}
