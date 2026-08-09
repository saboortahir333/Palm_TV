import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/debug/agent_startup_log.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/user_data_provider.dart';
import '../../auth/presentation/login_screen.dart';
import '../../navigation/presentation/main_app.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  static const _assetKey = 'assets/videos/Palm_TV_Video.mp4';

  late final Player _player;
  late final VideoController _videoController;

  bool _playbackStarted = false;
  bool _videoFinished = false;
  bool _hasNavigated = false;
  bool _didScheduleAuthCheck = false;

  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _completedSub;
  StreamSubscription<Duration>? _positionSub;
  Timer? _fallbackTimer;
  Duration _duration = Duration.zero;
  // #region agent log
  final Stopwatch _splashSw = Stopwatch();
  DateTime? _splashInitAt;
  // #endregion

  @override
  void initState() {
    super.initState();
    // #region agent log
    _splashInitAt = DateTime.now();
    _splashSw.start();
    agentStartupLog(
      location: 'splash_screen.dart:initState',
      message: 'splash initState entered',
      hypothesisId: 'D',
      data: {'t0': _splashInitAt!.millisecondsSinceEpoch},
    );
    // #endregion

    final playerSw = Stopwatch()..start();
    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 16 * 1024 * 1024,
      ),
    );
    _videoController = VideoController(_player);
    // #region agent log
    agentStartupLog(
      location: 'splash_screen.dart:initState',
      message: 'Player+VideoController created',
      hypothesisId: 'D',
      data: {'playerCreateMs': playerSw.elapsedMilliseconds},
    );
    // #endregion

    // Only end splash after real playback has started.
    // Idle `completed: true` must not skip the intro.
    _playingSub = _player.stream.playing.listen((playing) {
      if (playing) {
        _playbackStarted = true;
        // #region agent log
        agentStartupLog(
          location: 'splash_screen.dart:playing',
          message: 'playbackStarted=true (first visible frames)',
          hypothesisId: 'C',
          data: {'elapsedSinceSplashMs': _splashSw.elapsedMilliseconds},
        );
        // #endregion
      }
    });

    _completedSub = _player.stream.completed.listen((completed) {
      if (completed && _playbackStarted) {
        _onVideoFinished();
      }
    });

    _positionSub = _player.stream.position.listen((position) {
      final duration = _player.state.duration;
      if (duration > Duration.zero) {
        _duration = duration;
      }
      // Near end (handles completed not firing on some devices)
      if (_playbackStarted &&
          _duration > const Duration(milliseconds: 500) &&
          position >= _duration - const Duration(milliseconds: 350)) {
        _onVideoFinished();
      }
    });

    // Hard safety net only — long enough for a short brand intro
    _fallbackTimer = Timer(const Duration(seconds: 20), _onVideoFinished);

    _startSplashVideo();
  }

  Future<void> _startSplashVideo() async {
    try {
      await _player.setVolume(0);

      // Copy asset to a real file — more reliable than asset:/// on Android/media_kit
      final copySw = Stopwatch()..start();
      final fileUri = await _materializeAssetToTempFile();
      // #region agent log
      agentStartupLog(
        location: 'splash_screen.dart:_startSplashVideo',
        message: 'asset materialized to temp file',
        hypothesisId: 'C',
        data: {
          'copyMs': copySw.elapsedMilliseconds,
          'elapsedSinceSplashMs': _splashSw.elapsedMilliseconds,
          'fileUri': fileUri,
        },
      );
      // #endregion
      debugPrint('Splash video file: $fileUri');

      final openSw = Stopwatch()..start();
      await _player.open(Media(fileUri), play: true);
      // #region agent log
      agentStartupLog(
        location: 'splash_screen.dart:_startSplashVideo',
        message: 'player.open returned',
        hypothesisId: 'D',
        data: {
          'openMs': openSw.elapsedMilliseconds,
          'elapsedSinceSplashMs': _splashSw.elapsedMilliseconds,
        },
      );
      // #endregion
      await _player.setVolume(0);

      final platform = _player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty('volume', '0');
        await platform.setProperty('aid', 'no'); // force mute / no audio track
      }
    } catch (e, st) {
      debugPrint('Splash video failed: $e\n$st');
      // #region agent log
      agentStartupLog(
        location: 'splash_screen.dart:_startSplashVideo',
        message: 'splash video failed',
        hypothesisId: 'C',
        data: {
          'error': e.toString(),
          'elapsedSinceSplashMs': _splashSw.elapsedMilliseconds,
        },
      );
      // #endregion
      // Keep splash visible briefly so it doesn't flash straight to home
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      _onVideoFinished();
    }
  }

  Future<String> _materializeAssetToTempFile() async {
    final bytes = await rootBundle.load(_assetKey);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/Palm_TV_Video.mp4');
    await file.writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      flush: true,
    );
    // media_kit expects a file:// URI on all platforms
    return file.uri.toString();
  }

  void _onVideoFinished() {
    if (_videoFinished) return;
    _videoFinished = true;
    _fallbackTimer?.cancel();
    try {
      _player.pause();
    } catch (_) {}
    _tryNavigate();
  }

  void _tryNavigate() {
    if (_hasNavigated || !mounted || !_videoFinished) return;

    final auth = ref.read(authProvider);
    if (auth.isLoading) return;

    _hasNavigated = true;
    if (auth.isAuthenticated) {
      // Warm My List / history so Profile is instant.
      ref.read(userDataProvider.notifier).fetchUserData(silent: true);
    }
    final Widget next =
        auth.isAuthenticated ? const MainApp() : const LoginScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => next,
        transitionDuration: const Duration(milliseconds: 400),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _playingSub?.cancel();
    _completedSub?.cancel();
    _positionSub?.cancel();
    try {
      _player.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (!next.isLoading) _tryNavigate();
    });

    if (!_didScheduleAuthCheck) {
      _didScheduleAuthCheck = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final auth = ref.read(authProvider);
        if (!auth.isLoading) _tryNavigate();
      });
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(
        child: Video(
          controller: _videoController,
          controls: NoVideoControls,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
