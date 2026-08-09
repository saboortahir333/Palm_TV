import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/downloads/domain/download_model.dart';
import '../../features/navigation/provider/nav_provider.dart';
import '../../models/stream_model.dart';
import '../constants/api_endpoints.dart';
import '../models/video_quality_preference.dart';
import 'hls_quality_resolver.dart';
import '../navigation/navigator_key.dart';
import 'download_progress_notifier.dart';
import 'download_registry_service.dart';
import 'hls_offline_packager.dart';

/// Netflix-style offline downloads: native background engine, true pause/resume,
/// persistent queue across app kills, and Android progress notifications.
class DownloadService {
  static final DownloadService _instance = DownloadService._internal();
  factory DownloadService() => _instance;
  DownloadService._internal();

  static const String _group = 'palm_tv_downloads';
  // Every HLS segment goes through the native engine too (not raw Dio) so a
  // killed app process doesn't kill the transfer — WorkManager owns it once
  // it's enqueued. This group keeps segment updates from ever being confused
  // with movie-level progressive/chunked task updates.
  static const String _hlsSegGroup = 'palm_tv_downloads_hls_seg';
  static const int _maxParallelChunks = 4;
  static const String _prefsPrefix = 'palm_tv_downloads_';
  static const String _guestClaimKey = 'palm_tv_downloads_guest_claimed_by';
  static const String _pendingAddSuffix = '_pending_add';
  static const String _pendingRemoveSuffix = '_pending_remove';
  static const String _syncedSuffix = '_synced';

  /// Current account scope — downloads never mix across users.
  String _userKey = 'guest';

  /// Bumped on every scope switch so an in-flight write started by the previous
  /// account can never land in the current account's store.
  int _scopeVersion = 0;

  /// Writes are refused until the scope has been read successfully, so a failed
  /// read can never overwrite a user's library with an empty list.
  bool _scopeLoaded = false;

  Future<void> _initLock = Future.value();

  /// Registry writes that have not reached the server yet, so a download made
  /// on a plane still lands in the account's library once there is signal.
  final DownloadRegistryService _registry = DownloadRegistryService();
  Set<int> _pendingAdds = <int>{};
  Set<int> _pendingRemovals = <int>{};
  bool _syncing = false;
  bool _resyncRequested = false;

  Map<int, DownloadModel> _downloads = {};
  final Map<int, DownloadTask> _activeTasks = {};
  // In-flight HLS packs only — cleared once completed/canceled. Rebuilt from
  // disk on a fresh launch, since the plan itself is cheap to re-resolve.
  final Map<int, _HlsBatch> _hlsBatches = {};
  final HlsOfflinePackager _hlsPackager = HlsOfflinePackager();
  final DownloadProgressNotifier _hlsNotifier = DownloadProgressNotifier.instance;
  StreamSubscription<TaskUpdate>? _updatesSub;
  bool _engineReady = false;
  bool _engineStarting = false;
  Completer<void>? _engineCompleter;

  Function(List<DownloadModel>)? onDownloadsChanged;

  /// Optional: open Downloads tab when user taps a download notification.
  void Function(int videoId)? onNotificationTap;

  String get _userDirectory => 'downloads/$_userKey';

  /// Switch which user's downloads are loaded (call on login / logout / auth restore).
  Future<void> setUserScope({String? userId, String? email}) async {
    final next = _buildUserKey(userId: userId, email: email);
    if (next == _userKey && _scopeLoaded) {
      await initialize();
      unawaited(syncWithServer());
      return;
    }
    _scopeVersion++;
    _userKey = next;
    _scopeLoaded = false;
    _downloads = {};
    _activeTasks.clear();
    _pendingAdds = <int>{};
    _pendingRemovals = <int>{};
    await _adoptLegacyScopes(targetKey: next, email: email);
    await initialize();
    // Not awaited: the local library must render immediately, with the
    // account's registry folded in as soon as the network answers.
    unawaited(syncWithServer());
  }

  /// True once downloads are scoped to a real account — the registry is only
  /// meaningful for a signed-in user.
  bool get _isAccountScope => _userKey.startsWith('uid_');

  /// A person can have downloaded before their account id was known — while
  /// signed out, or on an app version that only had their email. Those
  /// libraries are folded into the id-scoped store once, so a returning user
  /// never opens Downloads to an empty tab.
  Future<void> _adoptLegacyScopes({
    required String targetKey,
    String? email,
  }) async {
    if (!targetKey.startsWith('uid_')) return;

    final prefs = await SharedPreferences.getInstance();
    final legacyKeys = <String>[];

    if (email != null && email.trim().isNotEmpty) {
      final emailKey = _buildUserKey(email: email);
      if (emailKey != targetKey) legacyKeys.add(emailKey);
    }

    // Signed-out downloads belong to the first account that signs in on this
    // device; after that the claim stops them hopping to another account.
    final claimedBy = prefs.getString(_guestClaimKey);
    if (claimedBy == null || claimedBy == targetKey) {
      legacyKeys.add('guest');
      await prefs.setString(_guestClaimKey, targetKey);
    }
    if (legacyKeys.isEmpty) return;

    final target = await _readScope(prefs, targetKey);
    var adopted = false;

    for (final legacyKey in legacyKeys) {
      final legacy = await _readScope(prefs, legacyKey);
      for (final entry in legacy.entries) {
        // The id-scoped library stays authoritative on conflict.
        if (target.containsKey(entry.key)) continue;
        target[entry.key] = entry.value;
        adopted = true;
      }
      await _clearScope(prefs, legacyKey);
    }

    if (adopted) {
      await _writeScope(prefs, targetKey, target.values.toList());
    }
  }

  static String _buildUserKey({String? userId, String? email}) {
    if (userId != null && userId.trim().isNotEmpty) {
      return 'uid_${userId.trim()}';
    }
    if (email != null && email.trim().isNotEmpty) {
      final safe =
          email.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
      return 'em_$safe';
    }
    return 'guest';
  }

  /// Call once at app start (before or with first download). Safe to call repeatedly.
  Future<void> ensureEngineReady() async {
    if (_engineReady) return;
    if (_engineStarting) {
      await _engineCompleter?.future;
      return;
    }

    _engineStarting = true;
    _engineCompleter = Completer<void>();

    try {
      // Without this, Android kills WorkManager workers when the Flutter
      // process dies. Foreground mode + a `running` notification is what
      // keeps the transfer alive after swipe-away / process kill.
      // Do NOT tighten Config.holdingQueue here: tasks waiting in that queue
      // are in-memory only and would be lost on kill before WorkManager owns them.
      await FileDownloader().configure(
        androidConfig: (Config.runInForeground, Config.always),
      );

      FileDownloader().configureNotificationForGroup(
        _group,
        running: const TaskNotification(
          'Downloading {displayName}',
          '{progress}  ·  {networkSpeed}',
        ),
        // No `complete:` here on purpose — completion is announced via our
        // own high-importance, sound-enabled notification (see
        // _handleStatusUpdate) instead of the engine's silent default one.
        error: const TaskNotification(
          'Download failed',
          '{displayName} — open Palm TV to retry',
        ),
        paused: const TaskNotification(
          'Download paused',
          '{displayName}  ·  {progress}',
        ),
        canceled: const TaskNotification(
          'Download canceled',
          '{displayName}',
        ),
        progressBar: true,
      );

      // HLS segments need a `running` notification for FGS / kill survival.
      // The actual title/body are set per pack in _downloadHlsPack so each
      // title gets its own card with real % progress — not "segments saved".
      FileDownloader().configureNotificationForGroup(
        _hlsSegGroup,
        running: const TaskNotification(
          'Downloading {displayName}',
          '{progress}',
        ),
        progressBar: true,
      );

      FileDownloader().registerCallbacks(
        group: _group,
        taskNotificationTapCallback: (task, notificationType) {
          final videoId = int.tryParse(task.metaData);
          if (videoId != null) {
            onNotificationTap?.call(videoId);
          }
          _openDownloadsTab();
        },
      );

      await _updatesSub?.cancel();
      _updatesSub = FileDownloader().updates.listen(
        _onTaskUpdate,
        onError: (e) => debugPrint('Download updates error: $e'),
      );

      await FileDownloader().start(
        doTrackTasks: true,
        doRescheduleKilledTasks: true,
        autoCleanDatabase: true,
      );

      // Do NOT request notification permission here — main() calls this before
      // an Activity exists, and a failed early ask permanently blocks the
      // system dialog. Permission is requested when the user taps Download.

      _engineReady = true;
      _engineCompleter?.complete();
    } catch (e, st) {
      debugPrint('Download engine init failed: $e\n$st');
      _engineCompleter?.completeError(e);
      rethrow;
    } finally {
      _engineStarting = false;
    }
  }

  Future<void> _requestNotificationPermission() async {
    try {
      // flutter_local_notifications path (HLS + our immediate progress card).
      await _hlsNotifier.requestPermission();

      // Native background_downloader path (survives app kill).
      final status = await FileDownloader()
          .permissions
          .status(PermissionType.notifications);
      if (status != PermissionStatus.granted) {
        await FileDownloader()
            .permissions
            .request(PermissionType.notifications);
      }
    } catch (e) {
      debugPrint('Notification permission request skipped: $e');
    }
  }

  void _openDownloadsTab() {
    try {
      final container = ProviderScope.containerOf(
        navigatorKey.currentContext!,
        listen: false,
      );
      container.read(navIndexProvider.notifier).state = 3;
    } catch (_) {
      // App may not be fully mounted yet.
    }
  }

  /// Serialized: auth restore can trigger several reloads in quick succession,
  /// and overlapping loads would race on the same store.
  Future<void> initialize() {
    final run = _initLock.then((_) => _loadCurrentScope()).catchError(
          (Object e) => debugPrint('Downloads: load failed ($e)'),
        );
    _initLock = run;
    return run;
  }

  Future<void> _loadCurrentScope() async {
    await ensureEngineReady();

    final version = _scopeVersion;
    final prefs = await SharedPreferences.getInstance();
    final loaded = await _readScope(prefs, _userKey);
    if (version != _scopeVersion) return;

    _downloads = loaded;
    _scopeLoaded = true;

    _pendingAdds = _readIdSet(prefs, '$_userKey$_pendingAddSuffix');
    _pendingRemovals = _readIdSet(prefs, '$_userKey$_pendingRemoveSuffix');

    // First run against the registry: everything already on this device is an
    // upload, never something the server "deleted".
    if (_isAccountScope &&
        prefs.getBool('$_prefsPrefix$_userKey$_syncedSuffix') != true) {
      _pendingAdds.addAll(_downloads.keys);
    }

    bool needsSave = false;

    // Sync with native downloader DB (downloads may have finished in background).
    for (final entry in _downloads.entries.toList()) {
      final model = entry.value;
      if (model.taskId == null || model.taskId!.isEmpty) continue;
      if (model.status == DownloadStatus.completed) continue;
      // HLS packs use a synthetic 'hls_<id>' marker, not a real engine task
      // id — they're reconciled separately below by rescanning segment files.
      if (model.taskId!.startsWith('hls_')) continue;

      final record = await FileDownloader().database.recordForId(model.taskId!);
      if (record == null) {
        if (model.status == DownloadStatus.downloading) {
          _downloads[entry.key] = model.copyWith(
            status: DownloadStatus.paused,
          );
          needsSave = true;
        }
        continue;
      }

      if (record.task is DownloadTask) {
        _activeTasks[entry.key] = record.task as DownloadTask;
      }
      final synced = await _modelFromRecord(model, record);
      if (synced.status != model.status ||
          synced.progress != model.progress ||
          synced.localPath != model.localPath) {
        _downloads[entry.key] = synced;
        needsSave = true;
      }
    }

    // A missing file must not erase the record. The title stays in the user's
    // library and can be fetched again — losing the row looks like data loss.
    for (final entry in _downloads.entries.toList()) {
      final model = entry.value;
      if (model.status != DownloadStatus.completed) continue;
      if (await localFileIsPlayable(model.localPath)) continue;
      _downloads[entry.key] = model.copyWith(
        status: DownloadStatus.error,
        progress: 0.0,
      );
      _activeTasks.remove(entry.key);
      needsSave = true;
    }

    if (version != _scopeVersion) return;
    if (needsSave) await _saveToPrefs();

    _notifyListeners();

    // HLS packs that were still "downloading" when the app process died:
    // their in-memory batch is gone, but the segments already fetched are
    // still on disk and any not-yet-finished native segment tasks are still
    // running in WorkManager. Re-running the start routine re-resolves the
    // plan, rescans disk, and re-enqueues only what's genuinely missing.
    for (final model in _downloads.values.toList()) {
      if (model.status != DownloadStatus.downloading) continue;
      if (!(model.taskId?.startsWith('hls_') ?? false)) continue;
      unawaited(
        _startHlsDownload(
          videoId: model.videoId,
          title: model.title,
          description: model.description,
          thumbnailUrl: model.thumbnailUrl,
          duration: model.duration,
          offlineUrl: model.networkUrl,
          targetHeight:
              model.qualityHeight ?? VideoQualityPreference.auto.targetHeight,
        ),
      );
    }
  }

  Future<Map<int, DownloadModel>> _readScope(
    SharedPreferences prefs,
    String userKey,
  ) async {
    for (final storeKey in ['$_prefsPrefix$userKey', '$_prefsPrefix${userKey}_bak']) {
      final raw = prefs.getString(storeKey);
      if (raw == null || raw.isEmpty) continue;

      final List<dynamic> decoded;
      try {
        decoded = json.decode(raw) as List<dynamic>;
      } catch (e) {
        debugPrint('Downloads: unreadable store $storeKey ($e)');
        continue; // fall through to the backup copy
      }

      final result = <int, DownloadModel>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final model = DownloadModel.fromMap(Map<String, dynamic>.from(item));
          if (model.videoId <= 0) continue;
          result[model.videoId] = await _refreshLocalPath(model);
        } catch (e) {
          // One bad record must never cost the user their whole library.
          debugPrint('Downloads: skipping corrupt record ($e)');
        }
      }
      return result;
    }
    return <int, DownloadModel>{};
  }

  Future<void> _writeScope(
    SharedPreferences prefs,
    String userKey,
    List<DownloadModel> items,
  ) async {
    final storeKey = '$_prefsPrefix$userKey';
    final previous = prefs.getString(storeKey);
    if (previous != null && previous.isNotEmpty) {
      await prefs.setString('${storeKey}_bak', previous);
    }
    await prefs.setString(
      storeKey,
      json.encode(items.map((e) => e.toMap()).toList()),
    );
  }

  Future<void> _clearScope(SharedPreferences prefs, String userKey) async {
    await prefs.remove('$_prefsPrefix$userKey');
    await prefs.remove('$_prefsPrefix${userKey}_bak');
  }

  Set<int> _readIdSet(SharedPreferences prefs, String suffixedKey) {
    final raw = prefs.getStringList('$_prefsPrefix$suffixedKey') ?? const [];
    return raw
        .map(int.tryParse)
        .whereType<int>()
        .where((id) => id > 0)
        .toSet();
  }

  Future<void> _savePendingQueues(int version) async {
    final userKey = _userKey;
    final adds = _pendingAdds.map((e) => '$e').toList();
    final removals = _pendingRemovals.map((e) => '$e').toList();

    final prefs = await SharedPreferences.getInstance();
    if (version != _scopeVersion) return;

    await prefs.setStringList(
      '$_prefsPrefix$userKey$_pendingAddSuffix',
      adds,
    );
    await prefs.setStringList(
      '$_prefsPrefix$userKey$_pendingRemoveSuffix',
      removals,
    );
  }

  void _queueRegistryAdd(int videoId) {
    if (!_isAccountScope) return;
    _pendingRemovals.remove(videoId);
    if (!_pendingAdds.add(videoId)) return;
    _drainRegistryQueue();
  }

  void _queueRegistryRemove(int videoId) {
    if (!_isAccountScope) return;
    _pendingAdds.remove(videoId);
    if (!_pendingRemovals.add(videoId)) return;
    _drainRegistryQueue();
  }

  /// Persist first, then attempt the push: a change made offline has to still
  /// be there after the app is killed.
  void _drainRegistryQueue() {
    final version = _scopeVersion;
    unawaited(
      _savePendingQueues(version).then((_) => syncWithServer(pullRemote: false)),
    );
  }

  /// Reconciles this device with the account's download library.
  ///
  /// Queued changes are pushed first, then the server list is pulled. If the
  /// network is unavailable the queues simply survive to the next attempt —
  /// nothing local is ever discarded on a failed sync.
  Future<void> syncWithServer({bool pullRemote = true}) async {
    if (!_isAccountScope || !_scopeLoaded) return;
    if (_syncing) {
      // Picked up by the pass already running instead of racing it.
      _resyncRequested = true;
      return;
    }

    _syncing = true;
    try {
      var pull = pullRemote;
      do {
        _resyncRequested = false;
        await _runSync(pull);
        pull = false;
      } while (_resyncRequested &&
          (_pendingAdds.isNotEmpty || _pendingRemovals.isNotEmpty));
    } catch (e) {
      debugPrint('Downloads: sync failed ($e)');
    } finally {
      _syncing = false;
    }
  }

  /// Returns false when the registry could not be reached, leaving the
  /// unsent items queued for the next attempt.
  Future<bool> _pushPendingQueue(int version) async {
    // Removals go first so re-adding a title after deleting it is not undone
    // by a stale queued delete.
    for (final videoId in _pendingRemovals.toList()) {
      if (!await _registry.unregister(videoId)) return false;
      if (version != _scopeVersion) return false;
      _pendingRemovals.remove(videoId);
    }

    for (final videoId in _pendingAdds.toList()) {
      if (!await _registry.register(videoId)) return false;
      if (version != _scopeVersion) return false;
      _pendingAdds.remove(videoId);
    }
    return true;
  }

  Future<void> _runSync(bool pullRemote) async {
    final version = _scopeVersion;
    final pushed = await _pushPendingQueue(version);
    // Whatever did get through is recorded, so a retry does not repeat it.
    await _savePendingQueues(version);

    if (!pushed || !pullRemote || version != _scopeVersion) return;

    final remote = await _registry.fetch();
    if (remote == null || version != _scopeVersion) return;

    var changed = false;
    final remoteIds = <int>{};

    for (final entry in remote) {
      remoteIds.add(entry.videoId);
      if (_downloads.containsKey(entry.videoId)) continue;

      // Downloaded on another device, or before a reinstall. The title belongs
      // in the library here too, ready to be fetched onto this device.
      _downloads[entry.videoId] = DownloadModel(
        videoId: entry.videoId,
        title: entry.title,
        description: entry.description,
        thumbnailUrl: entry.thumbnailUrl,
        duration: entry.duration,
        networkUrl: entry.networkUrl,
        localPath: '',
        status: DownloadStatus.error,
      );
      changed = true;
    }

    // Rows the server does not have were removed from another device. Anything
    // created here is still queued for upload, so it is excluded.
    for (final videoId in _downloads.keys.toList()) {
      if (remoteIds.contains(videoId) || _pendingAdds.contains(videoId)) {
        continue;
      }
      // Media sitting on this device is never deleted by a remote change — the
      // user removes it here, or it stays. Only rows this device cannot play
      // anyway are dropped.
      final model = _downloads[videoId]!;
      if (model.localPath.isNotEmpty && await File(model.localPath).exists()) {
        continue;
      }
      _downloads.remove(videoId);
      _activeTasks.remove(videoId);
      changed = true;
    }

    if (version != _scopeVersion) return;

    final prefs = await SharedPreferences.getInstance();
    if (version != _scopeVersion) return;
    await prefs.setBool('$_prefsPrefix$_userKey$_syncedSuffix', true);

    if (changed) {
      await _saveToPrefs();
      _notifyListeners();
    }
  }

  Future<DownloadModel> _refreshLocalPath(DownloadModel model) async {
    var directory = model.directory;
    var filename = model.filename;

    // Older records stored only an absolute path, which breaks whenever the OS
    // hands the app a new container (every iOS update / restore). Recover the
    // app-relative part so the file can still be found.
    if (directory == null || filename == null) {
      final normalized = model.localPath.replaceAll('\\', '/');
      final start = normalized.indexOf('/downloads/');
      if (start != -1) {
        final relative = normalized.substring(start + 1);
        final cut = relative.lastIndexOf('/');
        if (cut > 0) {
          directory ??= relative.substring(0, cut);
          filename ??= relative.substring(cut + 1);
        }
      }
    }
    if (directory == null || filename == null) return model;

    final docs = await getApplicationDocumentsDirectory();
    final path =
        '${docs.path}${Platform.pathSeparator}${directory.replaceAll('/', Platform.pathSeparator)}${Platform.pathSeparator}$filename';
    if (path == model.localPath &&
        model.directory != null &&
        model.filename != null) {
      return model;
    }
    return model.copyWith(
      localPath: path,
      directory: directory,
      filename: filename,
    );
  }

  Future<DownloadModel> _modelFromRecord(
    DownloadModel model,
    TaskRecord record,
  ) async {
    final path = await record.task.filePath();
    switch (record.status) {
      case TaskStatus.complete:
        return model.copyWith(
          status: DownloadStatus.completed,
          progress: 1.0,
          localPath: path,
          taskId: record.task.taskId,
        );
      case TaskStatus.running:
      case TaskStatus.enqueued:
      case TaskStatus.waitingToRetry:
        return model.copyWith(
          status: DownloadStatus.downloading,
          progress: record.progress.clamp(0.0, 1.0),
          localPath: path,
          taskId: record.task.taskId,
        );
      case TaskStatus.paused:
        return model.copyWith(
          status: DownloadStatus.paused,
          progress: record.progress.clamp(0.0, 1.0),
          localPath: path,
          taskId: record.task.taskId,
        );
      case TaskStatus.failed:
      case TaskStatus.notFound:
        return model.copyWith(
          status: DownloadStatus.error,
          taskId: record.task.taskId,
        );
      case TaskStatus.canceled:
        return model;
    }
  }

  void _onTaskUpdate(TaskUpdate update) {
    if (update.task.group == _hlsSegGroup) {
      final parts = update.task.metaData.split(':');
      if (parts.length == 3 && parts[0] == 'hls') {
        final videoId = int.tryParse(parts[1]);
        final index = int.tryParse(parts[2]);
        if (videoId != null && index != null) {
          unawaited(_handleHlsSegmentUpdate(videoId, index, update));
        }
      }
      return;
    }

    if (update.task.group != _group) return;

    final videoId = int.tryParse(update.task.metaData);
    if (videoId == null) return;

    if (update.task is DownloadTask) {
      _activeTasks[videoId] = update.task as DownloadTask;
    }

    switch (update) {
      case TaskStatusUpdate():
        unawaited(_handleStatusUpdate(videoId, update));
      case TaskProgressUpdate():
        _handleProgressUpdate(videoId, update);
    }
  }

  Future<void> _handleHlsSegmentUpdate(
    int videoId,
    int index,
    TaskUpdate update,
  ) async {
    final batch = _hlsBatches[videoId];
    final current = _downloads[videoId];
    if (batch == null ||
        current == null ||
        current.status != DownloadStatus.downloading) {
      return;
    }

    switch (update) {
      case TaskProgressUpdate():
        if (update.hasNetworkSpeed) {
          batch.lastSpeed = update.networkSpeedAsString;
        }
        await _reportHlsProgress(videoId, batch);

      case TaskStatusUpdate():
        switch (update.status) {
          case TaskStatus.complete:
          case TaskStatus.canceled:
          case TaskStatus.failed:
          case TaskStatus.notFound:
            batch.activeTaskIds.remove(update.task.taskId);
          default:
            return;
        }

        if (update.status == TaskStatus.complete) {
          batch.doneCount++;
        }

        if (batch.doneCount >= batch.total) {
          await _finalizeHlsPack(videoId, batch);
          return;
        }

        if (batch.activeTaskIds.isEmpty) {
          // Nothing left in flight but the pack isn't done — the batch
          // stalled (e.g. every retry on a segment was exhausted). Let the
          // user retry rather than sitting silently at a fixed percentage.
          _hlsBatches.remove(videoId);
          _downloads[videoId] = current.copyWith(status: DownloadStatus.error);
          _notifyListeners();
          await _saveToPrefs();
          await _hlsNotifier.showError(videoId: videoId, title: batch.title);
          return;
        }

        await _reportHlsProgress(videoId, batch);
    }
  }

  Future<void> _reportHlsProgress(int videoId, _HlsBatch batch) async {
    final current = _downloads[videoId];
    if (current == null) return;

    final progress = batch.total == 0 ? 0.0 : batch.doneCount / batch.total;
    final pct = (progress * 100).floor();
    final prevPct = (current.progress * 100).floor();
    if (pct == prevPct) return;

    _downloads[videoId] = current.copyWith(progress: progress);
    _notifyListeners();
    // Progress UI is the native engine notification only — posting a second
    // flutter_local_notifications card here is what caused the duplicate.
  }

  Future<void> _finalizeHlsPack(int videoId, _HlsBatch batch) async {
    final current = _downloads[videoId];
    if (current == null) return;

    final localPlaylist =
        _hlsPackager.buildLocalPlaylist(batch.mediaBody, batch.localNames);
    await File(batch.indexPath).writeAsString(localPlaylist, flush: true);

    _hlsBatches.remove(videoId);
    _downloads[videoId] = current.copyWith(
      status: DownloadStatus.completed,
      progress: 1.0,
      localPath: batch.indexPath,
    );
    _notifyListeners();
    await _saveToPrefs();
    await _hlsNotifier.showComplete(videoId: videoId, title: batch.title);
  }


  void _handleProgressUpdate(int videoId, TaskProgressUpdate update) {
    final current = _downloads[videoId];
    if (current == null) return;

    final p = update.progress;
    // Special sentinel values from the engine (failed/canceled/paused/etc.)
    if (p < 0) return;

    final progress = p.clamp(0.0, 1.0);
    final percent = (progress * 100).floor();
    final prevPercent = (current.progress * 100).floor();
    if (percent == prevPercent && current.status == DownloadStatus.downloading) {
      return;
    }

    _downloads[videoId] = current.copyWith(
      status: DownloadStatus.downloading,
      progress: progress,
      taskId: update.task.taskId,
    );
    _notifyListeners();
  }

  Future<void> _handleStatusUpdate(int videoId, TaskStatusUpdate update) async {
    final current = _downloads[videoId];
    if (current == null) {
      if (update.status == TaskStatus.canceled) return;
      return;
    }

    switch (update.status) {
      case TaskStatus.enqueued:
      case TaskStatus.running:
      case TaskStatus.waitingToRetry:
        _downloads[videoId] = current.copyWith(
          status: DownloadStatus.downloading,
          taskId: update.task.taskId,
        );
        _notifyListeners();
        unawaited(_saveToPrefs());

      case TaskStatus.paused:
        _downloads[videoId] = current.copyWith(
          status: DownloadStatus.paused,
          taskId: update.task.taskId,
        );
        _notifyListeners();
        await _saveToPrefs();

      case TaskStatus.complete:
        final path = await update.task.filePath();
        await _cacheSharedCopy(current.networkUrl, path);
        _downloads[videoId] = current.copyWith(
          status: DownloadStatus.completed,
          progress: 1.0,
          localPath: path,
          taskId: update.task.taskId,
        );
        _notifyListeners();
        await _saveToPrefs();
        await _hlsNotifier.showComplete(videoId: videoId, title: current.title);

      case TaskStatus.canceled:
        _activeTasks.remove(videoId);
        // Entry may already be removed by cancelDownload.
        if (_downloads.containsKey(videoId)) {
          await _deleteLocalArtifacts(current.localPath);
          _downloads.remove(videoId);
          _notifyListeners();
          await _saveToPrefs();
        }

      case TaskStatus.failed:
      case TaskStatus.notFound:
        // Prefer resume when the engine supports it (Netflix-style resilience).
        final downloadTask = update.task is DownloadTask
            ? update.task as DownloadTask
            : null;
        if (downloadTask != null &&
            await FileDownloader().taskCanResume(downloadTask)) {
          final resumed = await FileDownloader().resume(downloadTask);
          if (resumed) {
            _activeTasks[videoId] = downloadTask;
            _downloads[videoId] = current.copyWith(
              status: DownloadStatus.downloading,
              taskId: downloadTask.taskId,
            );
            _notifyListeners();
            await _saveToPrefs();
            return;
          }
        }
        _downloads[videoId] = current.copyWith(
          status: DownloadStatus.error,
          taskId: update.task.taskId,
        );
        _notifyListeners();
        await _saveToPrefs();
    }
  }

  /// Starts a download for the current user. Returns an error message, or null on success start.
  Future<String?> startDownload({
    required int videoId,
    required String title,
    String? description,
    String? thumbnailUrl,
    int? duration,
    required String networkUrl,
    List<StreamModel> streams = const [],
    VideoQualityPreference quality = VideoQualityPreference.auto,
  }) async {
    await ensureEngineReady();
    // Ensure Android progress notification can appear when user hits Download.
    await _requestNotificationPermission();

    if (_downloads.containsKey(videoId) &&
        _downloads[videoId]!.status == DownloadStatus.completed) {
      final existing = File(_downloads[videoId]!.localPath);
      if (await existing.exists()) {
        return null;
      }
    }

    if (_downloads[videoId]?.status == DownloadStatus.downloading) {
      return null;
    }

    // Resume paused download instead of restarting when possible.
    final paused = _downloads[videoId];
    if (paused != null && paused.status == DownloadStatus.paused) {
      await resumeDownload(videoId);
      return null;
    }

    if (networkUrl.isEmpty) {
      return 'This title cannot be downloaded for offline playback.';
    }

    // Quality-pin against the real playable source (same URL the player
    // uses) BEFORE resolveOfflineDownloadUrl's "prefer a progressive file"
    // heuristic collapses it. That heuristic exists for offline reliability,
    // but a raw progressive source has no rendition ladder — resolving
    // quality after the collapse (the old order) was a no-op, so downloads
    // silently grabbed whatever single file the API returned, regardless of
    // the user's quality preference.
    final targetHeight = quality.targetHeight;
    final qualityPinned = await HlsQualityResolver().resolve(
      playUrl: networkUrl,
      preference: quality,
      streams: streams,
    );

    final offlineUrl = ApiEndpoints.resolveOfflineDownloadUrl(
      qualityPinned,
      alternateUrls: [networkUrl],
    );
    if (offlineUrl == null || offlineUrl.isEmpty) {
      return 'This title cannot be downloaded for offline playback.';
    }

    _queueRegistryAdd(videoId);

    // Adaptive streams → download real HLS pack (playlist + segments) for offline play.
    if (ApiEndpoints.isHlsUrl(offlineUrl)) {
      return _startHlsDownload(
        videoId: videoId,
        title: title,
        description: description,
        thumbnailUrl: thumbnailUrl,
        duration: duration,
        offlineUrl: offlineUrl,
        targetHeight: targetHeight,
      );
    }

    try {
      final directory = _userDirectory;
      final ext = _extensionForUrl(offlineUrl);
      final filename = 'palm_tv_vid_$videoId$ext';

      final docs = await getApplicationDocumentsDirectory();
      final savePath =
          '${docs.path}${Platform.pathSeparator}${directory.replaceAll('/', Platform.pathSeparator)}${Platform.pathSeparator}$filename';

      // The engine's chunk stitcher opens this path directly and fails with
      // ENOENT rather than creating the account's folder itself.
      await File(savePath).parent.create(recursive: true);

      final reusable = await _findReusableLocalFile(offlineUrl);
      if (reusable != null) {
        if (reusable != savePath) {
          await File(reusable).copy(savePath);
        }
        _downloads[videoId] = DownloadModel(
          videoId: videoId,
          title: title,
          description: description,
          thumbnailUrl: thumbnailUrl,
          duration: duration,
          networkUrl: offlineUrl,
          localPath: savePath,
          status: DownloadStatus.completed,
          progress: 1.0,
          directory: directory,
          filename: filename,
          qualityHeight: targetHeight,
        );
        _notifyListeners();
        await _saveToPrefs();
        return null;
      }

      // Prefer multi-chunk when the server supports ranges (fast), else single stream
      // with true pause/resume (reliable / Netflix-like).
      final task = await _buildDownloadTask(
        videoId: videoId,
        title: title,
        url: offlineUrl,
        directory: directory,
        filename: filename,
      );

      _downloads[videoId] = DownloadModel(
        videoId: videoId,
        title: title,
        description: description,
        thumbnailUrl: thumbnailUrl,
        duration: duration,
        networkUrl: offlineUrl,
        localPath: savePath,
        status: DownloadStatus.downloading,
        progress: 0.0,
        taskId: task.taskId,
        directory: directory,
        filename: filename,
        qualityHeight: targetHeight,
      );
      _activeTasks[videoId] = task;
      _notifyListeners();
      unawaited(_saveToPrefs());

      // One notification only: the native engine's (also required for FGS so
      // the transfer survives process kill).
      FileDownloader().configureNotificationForTask(
        task,
        running: TaskNotification(
          'Downloading $title',
          '{progress}  ·  {networkSpeed}',
        ),
        // No `complete:` here on purpose — see _handleStatusUpdate.
        error: TaskNotification(
          'Download failed',
          '$title — open Palm TV to retry',
        ),
        paused: TaskNotification(
          'Download paused',
          '$title  ·  {progress}',
        ),
        canceled: TaskNotification(
          'Download canceled',
          title,
        ),
        progressBar: true,
      );

      final enqueued = await FileDownloader().enqueue(task);
      if (!enqueued) {
        _downloads[videoId] = _downloads[videoId]!.copyWith(
          status: DownloadStatus.error,
        );
        _activeTasks.remove(videoId);
        _notifyListeners();
        await _saveToPrefs();
        return 'Could not start download. Please try again.';
      }

      return null;
    } catch (e) {
      debugPrint('Download start error: $e');
      if (_downloads.containsKey(videoId)) {
        _downloads[videoId] = _downloads[videoId]!.copyWith(
          status: DownloadStatus.error,
        );
        _notifyListeners();
        await _saveToPrefs();
      }
      return 'Download failed. Check your connection and try again.';
    }
  }

  Future<String?> _startHlsDownload({
    required int videoId,
    required String title,
    String? description,
    String? thumbnailUrl,
    int? duration,
    required String offlineUrl,
    required int targetHeight,
  }) async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final packDir =
          '${docs.path}${Platform.pathSeparator}${_userDirectory.replaceAll('/', Platform.pathSeparator)}${Platform.pathSeparator}hls_$videoId';
      final indexPath = '$packDir${Platform.pathSeparator}index.m3u8';

      // Already packaged?
      if (await localFileIsPlayable(indexPath)) {
        _downloads[videoId] = DownloadModel(
          videoId: videoId,
          title: title,
          description: description,
          thumbnailUrl: thumbnailUrl,
          duration: duration,
          networkUrl: offlineUrl,
          localPath: indexPath,
          status: DownloadStatus.completed,
          progress: 1.0,
          directory: '$_userDirectory/hls_$videoId',
          filename: 'index.m3u8',
          qualityHeight: targetHeight,
        );
        _notifyListeners();
        await _saveToPrefs();
        return null;
      }

      final relativeDir = '$_userDirectory/hls_$videoId';
      final existingProgress = _downloads[videoId]?.progress ?? 0.0;
      _downloads[videoId] = DownloadModel(
        videoId: videoId,
        title: title,
        description: description,
        thumbnailUrl: thumbnailUrl,
        duration: duration,
        networkUrl: offlineUrl,
        localPath: indexPath,
        status: DownloadStatus.downloading,
        progress: existingProgress,
        taskId: 'hls_$videoId',
        directory: relativeDir,
        filename: 'index.m3u8',
        qualityHeight: targetHeight,
      );
      _notifyListeners();
      unawaited(_saveToPrefs());

      // Native group notification for HLS segments handles progress — no
      // second flutter_local_notifications card.
      unawaited(
        _downloadHlsPack(
          videoId: videoId,
          title: title,
          offlineUrl: offlineUrl,
          targetHeight: targetHeight,
          packDir: packDir,
          relativeDir: relativeDir,
          indexPath: indexPath,
        ),
      );

      return null;
    } catch (e) {
      debugPrint('HLS download start error: $e');
      return 'Download failed. Check your connection and try again.';
    }
  }

  /// Resolves the segment plan and hands every missing segment to the native
  /// background engine. Each segment is a real, OS-tracked WorkManager job
  /// from the moment `enqueueAll` returns, so it keeps running even if the
  /// app process is killed a moment later — only the in-memory [_HlsBatch]
  /// bookkeeping is lost on kill, and that is rebuilt cheaply by re-running
  /// this same method (see the resume path in [initialize]/[resumeDownload]),
  /// which re-checks disk and only re-enqueues what's still missing.
  Future<void> _downloadHlsPack({
    required int videoId,
    required String title,
    required String offlineUrl,
    required int targetHeight,
    required String packDir,
    required String relativeDir,
    required String indexPath,
  }) async {
    try {
      final plan = await _hlsPackager.resolvePlan(
        playlistUrl: offlineUrl,
        targetHeight: targetHeight,
      );

      final current = _downloads[videoId];
      if (current == null || current.status != DownloadStatus.downloading) {
        return; // Paused/canceled/removed while we were resolving the plan.
      }

      final dir = Directory(packDir);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      var doneCount = 0;
      final missing = <int>[];
      for (var i = 0; i < plan.localNames.length; i++) {
        final f = File('$packDir${Platform.pathSeparator}${plan.localNames[i]}');
        if (await f.exists() && await f.length() > 0) {
          doneCount++;
        } else {
          missing.add(i);
        }
      }

      final batch = _HlsBatch(
        packDir: packDir,
        indexPath: indexPath,
        mediaBody: plan.mediaBody,
        localNames: plan.localNames,
        doneCount: doneCount,
        title: title,
      );
      _hlsBatches[videoId] = batch;

      if (missing.isEmpty) {
        await _finalizeHlsPack(videoId, batch);
        return;
      }

      await _reportHlsProgress(videoId, batch);

      // One notification per title: group all segment tasks under a shared
      // groupNotificationId so the shade shows "Downloading <title>" + real
      // % progress bar (numFinished/numTotal), not "N segments saved".
      final groupNotificationId = 'hls_$videoId';
      final tasks = <DownloadTask>[
        for (final i in missing)
          DownloadTask(
            url: plan.segmentUrls[i],
            filename: plan.localNames[i],
            directory: relativeDir,
            baseDirectory: BaseDirectory.applicationDocuments,
            group: _hlsSegGroup,
            updates: Updates.statusAndProgress,
            retries: 5,
            priority: 5,
            metaData: 'hls:$videoId:$i',
            displayName: title,
            headers: const {'Accept': '*/*'},
          ),
      ];

      for (final task in tasks) {
        FileDownloader().configureNotificationForTask(
          task,
          running: TaskNotification(
            'Downloading $title',
            '{progress}',
          ),
          progressBar: true,
          groupNotificationId: groupNotificationId,
        );
      }

      batch.activeTaskIds.addAll(tasks.map((t) => t.taskId));

      // Enqueue in windows so WorkManager / memory is not flooded by
      // thousands of HLS segment tasks for a long title.
      const windowSize = 48;
      for (var offset = 0; offset < tasks.length; offset += windowSize) {
        final end = (offset + windowSize < tasks.length)
            ? offset + windowSize
            : tasks.length;
        final window = tasks.sublist(offset, end);
        final results = await FileDownloader().enqueueAll(window);
        for (var i = 0; i < window.length; i++) {
          if (!results[i]) batch.activeTaskIds.remove(window[i].taskId);
        }
        final current = _downloads[videoId];
        if (current == null || current.status != DownloadStatus.downloading) {
          return;
        }
      }
      if (batch.activeTaskIds.isEmpty && batch.doneCount < batch.total) {
        _hlsBatches.remove(videoId);
        _downloads[videoId] = _downloads[videoId]!.copyWith(
          status: DownloadStatus.error,
        );
        _notifyListeners();
        await _saveToPrefs();
        await _hlsNotifier.showError(videoId: videoId, title: title);
      }
    } catch (e) {
      debugPrint('HLS download error: $e');
      _hlsBatches.remove(videoId);
      if (!_downloads.containsKey(videoId)) return;
      if (_downloads[videoId]!.status != DownloadStatus.downloading) return;
      _downloads[videoId] = _downloads[videoId]!.copyWith(
        status: DownloadStatus.error,
      );
      _notifyListeners();
      await _saveToPrefs();
      await _hlsNotifier.showError(videoId: videoId, title: title);
    }
  }

  Future<DownloadTask> _buildDownloadTask({
    required int videoId,
    required String title,
    required String url,
    required String directory,
    required String filename,
  }) async {
    final supportsParallel = await _serverSupportsRanges(url);

    if (supportsParallel) {
      // Fast multi-connection download (same idea as Netflix CDN chunking).
      // Pause/resume is supported by the engine for ParallelDownloadTask chunks.
      return ParallelDownloadTask(
        url: url,
        chunks: _maxParallelChunks,
        filename: filename,
        directory: directory,
        baseDirectory: BaseDirectory.applicationDocuments,
        group: _group,
        updates: Updates.statusAndProgress,
        allowPause: true,
        retries: 5,
        // Priority 0 would use Android 14+ JobScheduler UIDT, which is NOT
        // persisted across process death. Priority 1 keeps WorkManager + FGS,
        // which is what actually continues after the app is killed.
        priority: 1,
        metaData: '$videoId',
        displayName: title,
        headers: const {
          'Accept': '*/*',
          'Connection': 'keep-alive',
        },
      );
    }

    return DownloadTask(
      url: url,
      filename: filename,
      directory: directory,
      baseDirectory: BaseDirectory.applicationDocuments,
      group: _group,
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 5,
      priority: 1,
      metaData: '$videoId',
      displayName: title,
      headers: const {
        'Accept': '*/*',
        'Connection': 'keep-alive',
      },
    );
  }

  Future<bool> _serverSupportsRanges(String url) async {
    try {
      final response = await FileDownloader().request(
        Request(url: url, httpRequestMethod: 'HEAD'),
      );
      final accept =
          (response.headers['accept-ranges'] ?? '').toLowerCase();
      final length =
          int.tryParse(response.headers['content-length'] ?? '') ?? 0;
      return accept.contains('bytes') && length > 2 * 1024 * 1024;
    } catch (_) {
      // Unknown — prefer reliable single-stream resume.
      return false;
    }
  }

  Future<void> pauseDownload(int videoId) async {
    final current = _downloads[videoId];
    if (current == null || current.status != DownloadStatus.downloading) {
      return;
    }

    // HLS pack download — segments are native tasks, so "pause" cancels the
    // handful still in flight; the rest stay on disk for the next resume.
    final hlsBatch = _hlsBatches[videoId];
    if (hlsBatch != null || (current.taskId?.startsWith('hls_') ?? false)) {
      _downloads[videoId] = current.copyWith(status: DownloadStatus.paused);
      _notifyListeners();
      unawaited(_saveToPrefs());
      if (hlsBatch != null && hlsBatch.activeTaskIds.isNotEmpty) {
        await FileDownloader()
            .cancelTasksWithIds(hlsBatch.activeTaskIds.toList());
      }
      _hlsBatches.remove(videoId);
      return;
    }

    final task = await _resolveTask(videoId);
    if (task == null) {
      _downloads[videoId] =
          current.copyWith(status: DownloadStatus.paused);
      _notifyListeners();
      await _saveToPrefs();
      return;
    }

    final paused = await FileDownloader().pause(task);
    if (paused) {
      _downloads[videoId] = current.copyWith(
        status: DownloadStatus.paused,
        taskId: task.taskId,
      );
    } else {
      // Engine couldn't pause immediately — still reflect user intent.
      _downloads[videoId] = current.copyWith(status: DownloadStatus.paused);
    }
    _notifyListeners();
    await _saveToPrefs();
  }

  Future<void> resumeDownload(int videoId) async {
    final current = _downloads[videoId];
    if (current == null ||
        (current.status != DownloadStatus.paused &&
            current.status != DownloadStatus.error)) {
      return;
    }

    await ensureEngineReady();

    // Resume HLS pack (reuses already-downloaded segments).
    if (ApiEndpoints.isHlsUrl(current.networkUrl) ||
        (current.taskId?.startsWith('hls_') ?? false) ||
        current.localPath.toLowerCase().endsWith('.m3u8')) {
      _downloads[videoId] = current.copyWith(status: DownloadStatus.pending);
      await _startHlsDownload(
        videoId: current.videoId,
        title: current.title,
        description: current.description,
        thumbnailUrl: current.thumbnailUrl,
        duration: current.duration,
        offlineUrl: current.networkUrl,
        // Keep the rendition this copy started at, so resuming reuses the
        // segments already on disk instead of mixing two renditions.
        targetHeight:
            current.qualityHeight ?? VideoQualityPreference.auto.targetHeight,
      );
      return;
    }

    final task = await _resolveTask(videoId);
    if (task != null) {
      if (await FileDownloader().taskCanResume(task)) {
        final ok = await FileDownloader().resume(task);
        if (ok) {
          _activeTasks[videoId] = task;
          _downloads[videoId] = current.copyWith(
            status: DownloadStatus.downloading,
            taskId: task.taskId,
          );
          _notifyListeners();
          await _saveToPrefs();
          return;
        }
      }
    }

    // Cannot resume partial — start a fresh download for this title.
    _downloads[videoId] = current.copyWith(status: DownloadStatus.pending);
    await startDownload(
      videoId: current.videoId,
      title: current.title,
      description: current.description,
      thumbnailUrl: current.thumbnailUrl,
      duration: current.duration,
      networkUrl: current.networkUrl,
      quality: VideoQualityPreference.fromTargetHeight(current.qualityHeight),
    );
  }

  Future<DownloadTask?> _resolveTask(int videoId) async {
    final cached = _activeTasks[videoId];
    if (cached != null) return cached;

    final model = _downloads[videoId];
    final taskId = model?.taskId;
    if (taskId == null || taskId.isEmpty) return null;

    final record = await FileDownloader().database.recordForId(taskId);
    if (record != null && record.task is DownloadTask) {
      final task = record.task as DownloadTask;
      _activeTasks[videoId] = task;
      return task;
    }
    return null;
  }

  /// Stops transfer and removes the download + partial files.
  Future<void> cancelDownload(int videoId) async {
    final current = _downloads[videoId];
    if (current == null) return;

    final hlsBatch = _hlsBatches.remove(videoId);
    if (hlsBatch != null && hlsBatch.activeTaskIds.isNotEmpty) {
      await FileDownloader()
          .cancelTasksWithIds(hlsBatch.activeTaskIds.toList());
    }
    await _hlsNotifier.cancel(videoId);

    final task = await _resolveTask(videoId);
    if (task != null) {
      await FileDownloader().cancelTaskWithId(task.taskId);
    } else if (current.taskId != null &&
        !current.taskId!.startsWith('hls_')) {
      await FileDownloader().cancelTaskWithId(current.taskId!);
    }

    await _deleteLocalArtifacts(current.localPath);
    _downloads.remove(videoId);
    _activeTasks.remove(videoId);
    _queueRegistryRemove(videoId);
    _notifyListeners();
    await _saveToPrefs();
  }

  Future<void> deleteDownload(int videoId) async {
    final download = _downloads[videoId];
    if (download == null) return;

    if (download.status == DownloadStatus.downloading ||
        download.status == DownloadStatus.paused) {
      await cancelDownload(videoId);
      return;
    }

    if (download.taskId != null) {
      try {
        await FileDownloader().database.deleteRecordWithId(download.taskId!);
      } catch (_) {}
    }

    await _deleteLocalArtifacts(download.localPath);
    _downloads.remove(videoId);
    _activeTasks.remove(videoId);
    _queueRegistryRemove(videoId);
    _notifyListeners();
    await _saveToPrefs();
  }

  Future<void> _deleteLocalArtifacts(String localPath) async {
    if (localPath.isEmpty) return;
    try {
      final file = File(localPath);
      if (await file.exists()) {
        // HLS packs live in a folder (…/hls_123/index.m3u8).
        if (localPath.toLowerCase().endsWith('.m3u8')) {
          final parent = file.parent;
          if (await parent.exists()) {
            await parent.delete(recursive: true);
            return;
          }
        }
        await file.delete();
      }
      final parts = Directory('$localPath.parts');
      if (await parts.exists()) {
        await parts.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('Error deleting download artifacts: $e');
    }
  }

  DownloadModel? getDownload(int videoId) => _downloads[videoId];

  /// Local file:// URI for a completed download, or null.
  Future<String?> offlinePlayUri(int videoId) async {
    final download = _downloads[videoId];
    if (download == null || download.status != DownloadStatus.completed) {
      return null;
    }
    if (!await localFileIsPlayable(download.localPath)) return null;
    return filePlayUri(download.localPath);
  }

  List<DownloadModel> getAllDownloads() {
    return _downloads.values.toList()
      ..sort((a, b) => b.videoId.compareTo(a.videoId));
  }

  static String filePlayUri(String localPath) {
    if (localPath.startsWith('file://')) return localPath;
    return Uri.file(localPath).toString();
  }

  static Future<bool> localFileIsPlayable(String localPath) async {
    if (localPath.isEmpty) return false;
    final file = File(localPath);
    if (!await file.exists()) return false;
    if (localPath.toLowerCase().endsWith('.m3u8')) {
      if (await file.length() < 16) return false;
      // Require at least one segment beside the playlist.
      final siblings = await file.parent.list().toList();
      return siblings.any(
        (e) =>
            e is File &&
            !e.path.toLowerCase().endsWith('.m3u8') &&
            e.path.contains('seg_'),
      );
    }
    return await file.length() >= 1024;
  }

  String _extensionForUrl(String url) {
    final lower = url.toLowerCase().split('?').first;
    if (lower.endsWith('.mkv')) return '.mkv';
    if (lower.endsWith('.mov')) return '.mov';
    if (lower.endsWith('.webm')) return '.webm';
    if (lower.endsWith('.m4v')) return '.m4v';
    return '.mp4';
  }

  Future<String> _sharedCachePath(String networkUrl) async {
    final appDocDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDocDir.path}/downloads/_shared');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final hash = networkUrl.hashCode.toUnsigned(32).toRadixString(16);
    return '${dir.path}${Platform.pathSeparator}cache_$hash${_extensionForUrl(networkUrl)}';
  }

  Future<void> _cacheSharedCopy(String networkUrl, String sourcePath) async {
    try {
      final shared = File(await _sharedCachePath(networkUrl));
      if (!await shared.exists()) {
        await File(sourcePath).copy(shared.path);
      }
    } catch (e) {
      debugPrint('Shared cache write skipped: $e');
    }
  }

  Future<String?> _findReusableLocalFile(String networkUrl) async {
    final shared = File(await _sharedCachePath(networkUrl));
    if (await localFileIsPlayable(shared.path)) {
      return shared.path;
    }

    for (final item in _downloads.values) {
      if (item.status != DownloadStatus.completed) continue;
      if (item.networkUrl != networkUrl) continue;
      if (await localFileIsPlayable(item.localPath)) {
        return item.localPath;
      }
    }
    return null;
  }

  Future<void> _saveToPrefs() async {
    // Never persist a library we have not successfully read back yet.
    if (!_scopeLoaded) return;

    final version = _scopeVersion;
    final userKey = _userKey;
    final items = _downloads.values.toList();

    final prefs = await SharedPreferences.getInstance();
    // The account may have switched while we waited — that write belongs to a
    // store we no longer own.
    if (version != _scopeVersion) return;

    await _writeScope(prefs, userKey, items);
  }

  void _notifyListeners() {
    onDownloadsChanged?.call(getAllDownloads());
  }
}

/// State for one HLS pack currently being fetched segment-by-segment through
/// the native background engine. [doneCount] is tracked incrementally as
/// segment tasks complete so progress updates stay O(1) instead of rescanning
/// the whole pack directory on every event.
class _HlsBatch {
  _HlsBatch({
    required this.packDir,
    required this.indexPath,
    required this.mediaBody,
    required this.localNames,
    required this.doneCount,
    required this.title,
  });

  final String packDir;
  final String indexPath;
  final String mediaBody;
  final List<String> localNames;
  final String title;
  int doneCount;
  final Set<String> activeTaskIds = <String>{};
  String? lastSpeed;

  int get total => localNames.length;
}
