import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Visible, silent progress notification for offline downloads.
///
/// Progress uses a DEFAULT-importance channel with sound/vibration off so the
/// shade entry actually appears on modern Android (LOW is often filtered).
/// Completion uses a separate HIGH-importance channel that plays a sound.
class DownloadProgressNotifier {
  DownloadProgressNotifier._();
  static final DownloadProgressNotifier instance = DownloadProgressNotifier._();

  // v2: previous "palm_tv_download_progress" was Importance.low; Android never
  // upgrades an existing channel's importance, so a new id is required.
  static const _channelId = 'palm_tv_download_progress_v2';
  static const _channelName = 'Downloads';
  static const _channelDesc = 'Offline download progress';

  static const _completeChannelId = 'palm_tv_download_complete';
  static const _completeChannelName = 'Download complete';
  static const _completeChannelDesc = 'Plays a sound when a download finishes';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Ask Android 13+ for POST_NOTIFICATIONS. Safe while an Activity is alive
  /// (i.e. after the user has opened the app). The OS only shows the dialog
  /// once until the user grants or denies.
  Future<void> requestPermission() async {
    await ensureReady();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
  }

  Future<void> ensureReady() async {
    if (_ready) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const init = InitializationSettings(android: androidInit);
    await _plugin.initialize(init);

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
        showBadge: false,
      ),
    );
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _completeChannelId,
        _completeChannelName,
        description: _completeChannelDesc,
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      ),
    );

    _ready = true;
  }

  Future<void> showProgress({
    required int videoId,
    required String title,
    required int progressPercent,
    bool indeterminate = false,
    String? speedLabel,
  }) async {
    await ensureReady();
    final pct = progressPercent.clamp(0, 100);
    final body = indeterminate
        ? 'Preparing…'
        : (speedLabel == null || speedLabel.isEmpty)
            ? '$pct%'
            : '$pct%  ·  $speedLabel';
    await _plugin.show(
      videoId,
      'Downloading $title',
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
          enableVibration: false,
          onlyAlertOnce: true,
          showProgress: true,
          maxProgress: 100,
          progress: indeterminate ? 0 : pct,
          indeterminate: indeterminate,
          ongoing: true,
          autoCancel: false,
          icon: '@mipmap/ic_launcher',
          category: AndroidNotificationCategory.progress,
        ),
      ),
      payload: 'download:$videoId',
    );
  }

  Future<void> showPaused({
    required int videoId,
    required String title,
    required int progressPercent,
  }) async {
    await ensureReady();
    await _plugin.show(
      videoId,
      'Download paused',
      '$title · ${progressPercent.clamp(0, 100)}%',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
          enableVibration: false,
          onlyAlertOnce: true,
          showProgress: true,
          maxProgress: 100,
          progress: progressPercent.clamp(0, 100),
          ongoing: false,
          autoCancel: true,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: 'download:$videoId',
    );
  }

  Future<void> showComplete({
    required int videoId,
    required String title,
  }) async {
    await ensureReady();
    await _plugin.show(
      videoId,
      'Download complete',
      '$title is ready to watch offline',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _completeChannelId,
          _completeChannelName,
          channelDescription: _completeChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          onlyAlertOnce: false,
          ongoing: false,
          autoCancel: true,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: 'download:$videoId',
    );
  }

  Future<void> showError({
    required int videoId,
    required String title,
  }) async {
    await ensureReady();
    await _plugin.show(
      videoId,
      'Download failed',
      '$title — open Palm TV to retry',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
          enableVibration: false,
          ongoing: false,
          autoCancel: true,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: 'download:$videoId',
    );
  }

  Future<void> cancel(int videoId) async {
    await _plugin.cancel(videoId);
  }
}
