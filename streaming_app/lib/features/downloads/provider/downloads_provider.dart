import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/video_quality_provider.dart';
import '../../../core/services/download_service.dart';
import '../../../models/stream_model.dart';
import '../domain/download_model.dart';

final downloadsProvider =
    StateNotifierProvider<DownloadsNotifier, List<DownloadModel>>((ref) {
  final notifier = DownloadsNotifier(ref);
  ref.listen<AuthState>(authProvider, (previous, next) {
    // Compared as strings: the cached session restores the id as a String while
    // the server returns it as a number, and that alone is not a user change.
    if (previous?.user?['id']?.toString() != next.user?['id']?.toString() ||
        previous?.user?['email']?.toString() !=
            next.user?['email']?.toString() ||
        previous?.isAuthenticated != next.isAuthenticated) {
      notifier.reloadForCurrentUser();
    }
  });
  return notifier;
});

class DownloadsNotifier extends StateNotifier<List<DownloadModel>> {
  DownloadsNotifier(this._ref) : super([]) {
    _service.onDownloadsChanged = (downloads) {
      if (mounted) state = List.from(downloads);
    };
    reloadForCurrentUser();
  }

  final Ref _ref;
  final DownloadService _service = DownloadService();
  Future<void> _pending = Future.value();

  /// Serialized: auth restore fires more than once on a cold start, and two
  /// overlapping scope switches could leave the UI on the wrong account.
  Future<void> reloadForCurrentUser() {
    final run = _pending.then((_) => _reloadForCurrentUser());
    _pending = run.catchError((Object _) {});
    return run;
  }

  Future<void> _reloadForCurrentUser() async {
    final storage = _ref.read(storageServiceProvider);
    final auth = _ref.read(authProvider);

    // The persisted id is the fallback so a cold start never scopes downloads
    // to the email key while the profile request is still in flight.
    final userId = auth.user?['id']?.toString() ?? await storage.getUserId();
    final email =
        auth.user?['email']?.toString() ?? await storage.getUserEmail();

    await _service.ensureEngineReady();

    await _service.setUserScope(
      userId: auth.isAuthenticated ? userId : null,
      email: auth.isAuthenticated ? email : null,
    );

    if (!mounted) return;
    state = _service.getAllDownloads();
  }

  /// Returns null on ok, or an error message for the UI.
  Future<String?> startDownload({
    required int videoId,
    required String title,
    String? description,
    String? thumbnailUrl,
    int? duration,
    required String networkUrl,
    List<StreamModel> streams = const [],
  }) async {
    // Downloads follow the same quality the user chose for playback.
    await _ref.read(videoQualityProvider.notifier).ready;

    return _service.startDownload(
      videoId: videoId,
      title: title,
      description: description,
      thumbnailUrl: thumbnailUrl,
      duration: duration,
      networkUrl: networkUrl,
      streams: streams,
      quality: _ref.read(effectiveVideoQualityProvider),
    );
  }

  /// Pulls the account's download library from the server.
  Future<void> refresh() async {
    await _service.syncWithServer();
    if (!mounted) return;
    state = _service.getAllDownloads();
  }

  Future<void> pauseDownload(int videoId) {
    return _service.pauseDownload(videoId);
  }

  Future<void> resumeDownload(int videoId) {
    return _service.resumeDownload(videoId);
  }

  Future<void> cancelDownload(int videoId) {
    return _service.cancelDownload(videoId);
  }

  Future<void> deleteDownload(int videoId) {
    return _service.deleteDownload(videoId);
  }
}
