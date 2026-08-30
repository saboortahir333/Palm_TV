import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import 'clips_network_policy.dart';
import 'clips_playback_telemetry.dart';

class _PreloadSlot {
  int index = -1;
  VideoPlayerController? controller;
  int generation = 0;
}

/// Active player + ahead/behind pre-initialized controllers (disk-cache proxy URIs).
///
/// Memory: each ExoPlayer instance typically adds ~15–30 MB on mid-range Android
/// for short MP4 reels (decoder + surface + buffer). With 1 active + 2 preload
/// slots, expect ~45–90 MB peak — acceptable on 3–4 GB RAM devices when clips
/// are short and slots are disposed on tier-critical / screen exit.
class ClipsReelsController extends ChangeNotifier {
  static const _initTimeout = Duration(seconds: 18);

  final ClipsPlaybackTelemetry telemetry;

  VideoPlayerController? _active;
  final _ahead = _PreloadSlot();
  final _behind = _PreloadSlot();
  int activeIndex = -1;
  String? lastError;
  int _activateGeneration = 0;
  VoidCallback? _bufferingListener;
  bool _startedPlayback = false;
  bool _wasBuffering = false;

  ClipsReelsController({ClipsPlaybackTelemetry? telemetry})
      : telemetry = telemetry ?? ClipsPlaybackTelemetry();

  VideoPlayerController? get activeController => _active;

  int get activeControllerCount {
    var count = _active != null ? 1 : 0;
    if (_ahead.controller != null) count++;
    if (_behind.controller != null) count++;
    return count;
  }

  bool isReadyAt(int index) =>
      index == activeIndex &&
      _active != null &&
      _active!.value.isInitialized &&
      lastError == null;

  bool isPreloadedAt(int index) {
    for (final slot in [_ahead, _behind]) {
      if (slot.index == index &&
          slot.controller != null &&
          slot.controller!.value.isInitialized) {
        return true;
      }
    }
    return false;
  }

  Future<void> activate({
    required int index,
    required Uri playUri,
    required ClipsNetworkTier tier,
    bool force = false,
    bool diskCacheHit = false,
    bool urlWarmed = false,
    bool isHls = false,
  }) async {
    final generation = ++_activateGeneration;
    telemetry.markActivationStart(index);

    if (!force &&
        index == activeIndex &&
        _active != null &&
        _active!.value.isInitialized &&
        lastError == null) {
      if (!_active!.value.isPlaying) {
        await _active!.play();
        notifyListeners();
      }
      telemetry.markFirstFrame(
        index,
        warmed: urlWarmed,
        diskCacheHit: diskCacheHit,
        preloadSlotHit: false,
        tier: tier,
      );
      return;
    }

    lastError = null;
    notifyListeners();

    final preloaded = _takePreloaded(index);
    if (preloaded != null) {
      await _disposeActive();
      if (generation != _activateGeneration) {
        await preloaded.dispose();
        return;
      }
      _active = preloaded;
      activeIndex = index;
      _startedPlayback = false;
      _wasBuffering = false;
      _attachBufferingListener(_active!);
      await _active!.setVolume(1.0);
      await _active!.play();
      _startedPlayback = true;
      telemetry.markFirstFrame(
        index,
        warmed: urlWarmed,
        diskCacheHit: diskCacheHit,
        preloadSlotHit: true,
        tier: tier,
      );
      notifyListeners();
      return;
    }

    await _disposeActive();
    if (generation != _activateGeneration) return;
    activeIndex = index;
    _startedPlayback = false;
    _wasBuffering = false;

    VideoPlayerController? controller;
    try {
      controller = _createController(playUri, isHls: isHls);
      _active = controller;
      _attachBufferingListener(controller);
      notifyListeners();

      await controller.initialize().timeout(_initTimeout);
      if (generation != _activateGeneration) {
        await controller.dispose();
        if (identical(controller, _active)) {
          _active = null;
          activeIndex = -1;
        }
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(1.0);
      await controller.play();
      _startedPlayback = true;
      telemetry.markFirstFrame(
        index,
        warmed: urlWarmed,
        diskCacheHit: diskCacheHit,
        preloadSlotHit: false,
        tier: tier,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('ClipsReelsController.activate failed: $e');
      lastError = 'Could not start playback';
      if (controller != null && identical(controller, _active)) {
        await _disposeActive();
      } else {
        await controller?.dispose();
      }
      if (generation == _activateGeneration) {
        activeIndex = -1;
      }
      notifyListeners();
    }
  }

  /// Pre-initialize adjacent controller via proxy URI (reuses disk-cache bytes).
  Future<void> preload({
    required int index,
    required Uri playUri,
    required bool isHls,
    required bool ahead,
  }) async {
    if (index == activeIndex) return;

    final slot = ahead ? _ahead : _behind;
    if (slot.index == index &&
        slot.controller != null &&
        slot.controller!.value.isInitialized) {
      return;
    }

    final generation = ++slot.generation;
    final previous = slot.controller;
    slot.controller = null;
    slot.index = -1;
    await previous?.dispose();
    if (generation != slot.generation) return;

    try {
      final controller = _createController(playUri, isHls: isHls);
      await controller.initialize().timeout(_initTimeout);
      if (generation != slot.generation) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.pause();
      slot.controller = controller;
      slot.index = index;
      debugPrint(
        '[ClipsReels] preload slot ready index=$index ahead=$ahead '
        '(activeControllers=$activeControllerCount, est. ~15-30MB each)',
      );
      notifyListeners();
    } catch (e) {
      debugPrint('ClipsReelsController.preload[$index] failed: $e');
      if (generation == slot.generation) {
        await slot.controller?.dispose();
        slot.controller = null;
        slot.index = -1;
      }
    }
  }

  Future<void> pause() async {
    await _active?.pause();
    notifyListeners();
  }

  Future<void> resume() async {
    if (_active != null && _active!.value.isInitialized) {
      await _active!.play();
      notifyListeners();
    }
  }

  Future<void> togglePlayPause() async {
    final c = _active;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      await c.play();
    }
    notifyListeners();
  }

  VideoPlayerController _createController(Uri playUri, {required bool isHls}) {
    return VideoPlayerController.networkUrl(
      playUri,
      formatHint: isHls ? VideoFormat.hls : VideoFormat.other,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
  }

  VideoPlayerController? _takePreloaded(int index) {
    for (final slot in [_ahead, _behind]) {
      if (slot.index == index &&
          slot.controller != null &&
          slot.controller!.value.isInitialized) {
        final controller = slot.controller;
        slot.controller = null;
        slot.index = -1;
        return controller;
      }
    }
    return null;
  }

  void _attachBufferingListener(VideoPlayerController controller) {
    _detachBufferingListener();
    _bufferingListener = () {
      final buffering = controller.value.isBuffering;
      if (_startedPlayback && buffering && !_wasBuffering) {
        telemetry.markRebuffer();
      }
      _wasBuffering = buffering;
    };
    controller.addListener(_bufferingListener!);
  }

  void _detachBufferingListener() {
    if (_bufferingListener != null && _active != null) {
      _active!.removeListener(_bufferingListener!);
    }
    _bufferingListener = null;
  }

  Future<void> _disposeActive() async {
    _detachBufferingListener();
    final c = _active;
    _active = null;
    if (c != null) {
      try {
        await c.dispose();
      } catch (_) {}
    }
  }

  Future<void> _disposeSlot(_PreloadSlot slot) async {
    final c = slot.controller;
    slot.controller = null;
    slot.index = -1;
    if (c != null) {
      try {
        await c.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _activateGeneration++;
    telemetry.logSummaryReport();
    unawaited(_disposeActive());
    unawaited(_disposeSlot(_ahead));
    unawaited(_disposeSlot(_behind));
    super.dispose();
  }
}
