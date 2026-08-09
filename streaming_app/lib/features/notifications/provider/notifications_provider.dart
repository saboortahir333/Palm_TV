import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../models/app_notification.dart';

/// Local notification inbox (persisted). There is no list API on the backend yet;
/// FCM / local events write here so the bell badge and Notifications page stay in sync.
class NotificationInbox extends ChangeNotifier {
  NotificationInbox._();
  static final NotificationInbox instance = NotificationInbox._();

  static const _storageKey = 'palm_tv_notifications_v1';
  static const _seededKey = 'palm_tv_notifications_seeded_v1';

  List<AppNotification> _items = [];
  bool _ready = false;

  List<AppNotification> get items => List.unmodifiable(_items);
  bool get isReady => _ready;
  int get unreadCount => _items.where((n) => !n.isRead).length;

  Future<void> init() async {
    await _load();
    await _seedIfNeeded();
    _ready = true;
    notifyListeners();
  }

  Future<void> refresh() async {
    await _load();
    notifyListeners();
  }

  Future<void> add(AppNotification notification) async {
    await _load();
    _items.removeWhere((n) => n.id == notification.id);
    _items.insert(0, notification);
    _trim();
    await _save();
    notifyListeners();
  }

  /// Persist from an FCM-style payload (works from UI isolate and background handler).
  static Future<void> persistRemoteMessage({
    required String? messageId,
    required String? title,
    required String? body,
    required Map<String, dynamic> data,
  }) async {
    final resolvedTitle = (title ?? data['title']?.toString() ?? '').trim();
    final resolvedBody = (body ?? data['body']?.toString() ?? '').trim();
    if (resolvedTitle.isEmpty && resolvedBody.isEmpty) return;

    final id = (messageId != null && messageId.isNotEmpty)
        ? messageId
        : 'fcm_${DateTime.now().millisecondsSinceEpoch}';

    final type = data['type']?.toString() ??
        (data.containsKey('channel_id') || data.containsKey('slug')
            ? AppNotification.typeLive
            : data.containsKey('video_id')
                ? AppNotification.typeNewContent
                : AppNotification.typeSystem);

    final notification = AppNotification(
      id: id,
      title: resolvedTitle.isEmpty ? 'Palm TV' : resolvedTitle,
      body: resolvedBody.isEmpty ? 'You have a new update' : resolvedBody,
      type: type,
      createdAt: DateTime.now(),
      isRead: false,
      videoId: data['video_id']?.toString(),
      channelId: data['channel_id']?.toString(),
      channelSlug: data['slug']?.toString(),
      imageUrl: data['image']?.toString() ?? data['image_url']?.toString(),
    );

    final prefs = await SharedPreferences.getInstance();
    final existing = _decodeList(prefs.getString(_storageKey));
    existing.removeWhere((n) => n.id == notification.id);
    existing.insert(0, notification);
    while (existing.length > 100) {
      existing.removeLast();
    }
    await prefs.setString(
      _storageKey,
      jsonEncode(existing.map((e) => e.toJson()).toList()),
    );

    if (instance._ready) {
      instance._items = existing;
      instance.notifyListeners();
    }
  }

  Future<void> markAsRead(String id) async {
    final index = _items.indexWhere((n) => n.id == id);
    if (index < 0 || _items[index].isRead) return;
    _items[index] = _items[index].copyWith(isRead: true);
    await _save();
    notifyListeners();
  }

  Future<void> markAllAsRead() async {
    if (unreadCount == 0) return;
    _items = _items.map((n) => n.copyWith(isRead: true)).toList();
    await _save();
    notifyListeners();
  }

  Future<void> remove(String id) async {
    _items.removeWhere((n) => n.id == id);
    await _save();
    notifyListeners();
  }

  Future<void> clearAll() async {
    _items = [];
    await _save();
    notifyListeners();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _items = _decodeList(prefs.getString(_storageKey));
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_items.map((e) => e.toJson()).toList()),
    );
  }

  void _trim() {
    while (_items.length > 100) {
      _items.removeLast();
    }
  }

  static List<AppNotification> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final items = list
          .whereType<Map>()
          .map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    } catch (_) {
      return [];
    }
  }

  Future<void> _seedIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_seededKey) == true) return;
    if (_items.isNotEmpty) {
      await prefs.setBool(_seededKey, true);
      return;
    }

    final now = DateTime.now();
    _items = [
      AppNotification(
        id: 'seed_welcome',
        title: 'Welcome to Palm TV',
        body: 'Stream, download, and continue watching your favourite shows.',
        type: AppNotification.typeSystem,
        createdAt: now.subtract(const Duration(minutes: 5)),
      ),
      AppNotification(
        id: 'seed_new_content',
        title: 'New content just dropped',
        body: 'Fresh titles are waiting on your Home screen. Tap Play to start.',
        type: AppNotification.typeNewContent,
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
      AppNotification(
        id: 'seed_mylist',
        title: 'Build your My List',
        body: 'Save shows you love and find them anytime under My List.',
        type: AppNotification.typePromo,
        createdAt: now.subtract(const Duration(hours: 8)),
      ),
      AppNotification(
        id: 'seed_download',
        title: 'Download for offline',
        body: 'Grab episodes over Wi‑Fi and watch without using mobile data.',
        type: AppNotification.typeDownload,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      AppNotification(
        id: 'seed_live',
        title: 'Stay in the loop',
        body: 'We\'ll notify you when new episodes and live events go live.',
        type: AppNotification.typeLive,
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ];
    await _save();
    await prefs.setBool(_seededKey, true);
  }
}

final notificationInboxProvider =
    ChangeNotifierProvider<NotificationInbox>((ref) {
  final inbox = NotificationInbox.instance;
  inbox.init();
  return inbox;
});

final unreadNotificationCountProvider = Provider<int>((ref) {
  return ref.watch(notificationInboxProvider).unreadCount;
});
