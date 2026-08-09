import 'dart:convert';
import 'dart:developer';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../features/notifications/provider/notifications_provider.dart';
import '../../features/player/live_playback_router.dart';
import '../../features/player/presentation/video_details_screen.dart';
import '../../models/video_model.dart';
import '../navigation/navigator_key.dart';
import '../network/api_client.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  log('Handling a background message: ${message.messageId}');
  await NotificationInbox.persistRemoteMessage(
    messageId: message.messageId,
    title: message.notification?.title,
    body: message.notification?.body,
    data: message.data,
  );
}

class PushNotificationService {
  final ApiClient _apiClient;

  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  PushNotificationService(this._apiClient);

  Future<void> initialize() async {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
      await _requestPermissions();
      await _setupLocalNotifications();
      _startListeningForForegroundMessages();
      await _setupNotificationRouting();
      await subscribeToLiveEvents();
    } catch (e) {
      log('Error initializing Push Notifications: $e');
    }
  }

  Future<void> subscribeToLiveEvents() async {
    try {
      await FirebaseMessaging.instance.subscribeToTopic('live_events');
      log('Subscribed to FCM topic live_events');
    } catch (e) {
      log('Error subscribing to live_events: $e');
    }
  }

  Future<void> _setupNotificationRouting() async {
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _handleNotificationPayload(message.data);
    });

    final initialMessage =
        await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        _handleNotificationPayload(initialMessage.data);
      });
    }
  }

  void _handleNotificationPayload(Map<String, dynamic> data) async {
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final type = data['type']?.toString();
    final slug = data['slug']?.toString();
    final channelId = data['channel_id']?.toString();

    final isLive = type == 'live' ||
        (slug != null && slug.isNotEmpty) ||
        (channelId != null &&
            channelId.isNotEmpty &&
            !data.containsKey('video_id'));

    if (isLive) {
      if (slug != null && slug.isNotEmpty) {
        log('Navigating to live channel slug: $slug from notification');
        final ctx = navigatorKey.currentContext;
        if (ctx == null) return;
        await openLiveChannelBySlug(ctx, _apiClient, slug);
        return;
      }
      if (channelId != null && channelId.isNotEmpty) {
        try {
          final response = await _apiClient.dio.get('v1/live/channels');
          final list = response.data['data']?['channels'] as List? ?? [];
          for (final raw in list) {
            if (raw is! Map) continue;
            if (raw['id']?.toString() == channelId) {
              final s = raw['slug']?.toString();
              if (s != null && s.isNotEmpty) {
                final ctx = navigatorKey.currentContext;
                if (ctx == null) return;
                await openLiveChannelBySlug(ctx, _apiClient, s);
                return;
              }
            }
          }
        } catch (e) {
          log('Error resolving live channel for notification: $e');
        }
      }
    }

    if (data.containsKey('video_id')) {
      final videoId = data['video_id'];
      log('Navigating to video ID: $videoId from notification tap');
      try {
        final response = await _apiClient.dio.get('v1/media/video/$videoId');
        if (response.statusCode == 200) {
          final responseData = response.data['data'] ?? response.data;
          final videoModel = VideoModel.fromJson(
            Map<String, dynamic>.from(responseData as Map),
          );
          final ctx = navigatorKey.currentContext;
          if (ctx == null) return;
          Navigator.push(
            ctx,
            MaterialPageRoute(
              builder: (_) => VideoDetailsScreen(video: videoModel),
            ),
          );
        }
      } catch (e) {
        log('Error fetching video for notification route: $e');
      }
    }
  }

  Future<void> _requestPermissions() async {
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
    log('User granted permission: ${settings.authorizationStatus}');
  }

  Future<void> _setupLocalNotifications() async {
    const androidInit =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestSoundPermission: true,
      requestBadgePermission: true,
      requestAlertPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        if (details.payload != null) {
          try {
            final data = jsonDecode(details.payload!);
            _handleNotificationPayload(Map<String, dynamic>.from(data as Map));
          } catch (e) {
            log('Error parsing notification payload: $e');
          }
        }
      },
    );

    const channel = AndroidNotificationChannel(
      'high_importance_channel',
      'High Importance Notifications',
      description: 'This channel is used for important notifications.',
      importance: Importance.max,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  void _startListeningForForegroundMessages() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      log('Received a foreground message: ${message.messageId}');
      final notification = message.notification;
      final android = message.notification?.android;

      NotificationInbox.persistRemoteMessage(
        messageId: message.messageId,
        title: notification?.title,
        body: notification?.body,
        data: message.data,
      );

      if (notification != null && android != null) {
        _localNotifications.show(
          notification.hashCode,
          notification.title,
          notification.body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              'high_importance_channel',
              'High Importance Notifications',
              channelDescription:
                  'This channel is used for important notifications.',
              icon: android.smallIcon ?? '@mipmap/ic_launcher',
              importance: Importance.max,
              priority: Priority.high,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
          payload: jsonEncode(message.data),
        );
      }
    });
  }

  Future<void> syncDeviceToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        log('FCM Token: $token');
        await _apiClient.dio.post(
          'v1/user/fcm-token',
          data: {'fcm_token': token},
        );
      }
      await subscribeToLiveEvents();
    } catch (e) {
      log('Error syncing FCM token: $e');
    }
  }
}
