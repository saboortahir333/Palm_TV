import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:palm_tv/core/constants/api_endpoints.dart';
import 'package:palm_tv/core/ads/ads_service.dart';
import 'package:palm_tv/core/constants/app_colors.dart';
import 'package:palm_tv/core/providers/auth_provider.dart';
import 'package:palm_tv/core/providers/user_data_provider.dart';
import 'package:palm_tv/core/providers/video_quality_provider.dart';
import 'package:palm_tv/core/models/video_quality_preference.dart';
import 'package:palm_tv/core/services/download_service.dart';
import 'package:palm_tv/core/services/hls_quality_resolver.dart';
import 'package:palm_tv/core/services/media_service.dart';
import 'package:palm_tv/features/home/provider/home_feed_provider.dart';
import 'package:palm_tv/features/player/presentation/netflix_controls_widget.dart';
import 'package:palm_tv/models/live_channel_model.dart';
import 'package:palm_tv/models/video_model.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class VideoPlayerScreen extends ConsumerStatefulWidget {
  final VideoModel video;
  final int? resumeSeconds;

  /// Parent series id when [video] is an episode playable.
  /// History is saved against this id + [episodeId].
  final int? seriesVideoId;

  /// Episode row id when playing a season episode (not a movie).
  final int? episodeId;

  /// Live TV mode: no seek/resume/watch-history, LIVE chrome, reconnect.
  final bool isLive;

  /// Ordered HLS backups from the playback descriptor (Phase 3 failover).
  final List<String> liveFallbackUrls;

  /// Listing metadata for live favorites (Phase 4).
  final LiveChannelModel? liveChannel;

  /// Backend hint (`suggested_max_height`) — Live Auto is capped to this.
  final int? suggestedMaxHeight;

  const VideoPlayerScreen({
    super.key,
    required this.video,
    this.resumeSeconds,
    this.seriesVideoId,
    this.episodeId,
    this.isLive = false,
    this.liveFallbackUrls = const [],
    this.liveChannel,
    this.suggestedMaxHeight,
  });

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  late final Player _player;
  late final VideoController _videoController;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription? _errorSub;
  Timer? _historyTimer;
  Timer? _stallWatchTimer;
  String? _error;
  bool _isBuffering = true;
  bool _playbackStarted = false;
  bool _isReconnecting = false;
  bool _liveBuffering = false;
  bool _loweringQuality = false;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 3;
  static const int _maxLiveQualitySteps = 4;
  int _liveQualitySteps = 0;
  int _liveUrlIndex = 0;
  late final List<String> _livePlayUrls;
  /// Dynamic height cap for live (starts from Auto/API hint; steps down on stall).
  late int _liveHeightCap;
  bool _liveRecoveryInFlight = false;
  DateTime? _liveBufferingSince;
  int _lastLivePositionMs = -1;
  int _lastSavedSeconds = -1;
  bool _resumeApplied = false;

  /// Flips true the moment we start tearing down (back pressed / disposing).
  /// Every async continuation checks this before touching the player or
  /// `ref`, so nothing can resurrect playback or crash after the route
  /// has started closing.
  bool _isClosing = false;

  late final bool _authenticated;
  late final MediaService _mediaService;

  @override
  void initState() {
    super.initState();

    // Cache provider values while the ConsumerState is alive. Async history
    // writes must never access ref after this route has been disposed.
    _authenticated = ref.read(authProvider).isAuthenticated;
    _mediaService = ref.read(mediaServiceProvider);

    _livePlayUrls = [
      if (widget.video.videoUrl.isNotEmpty) widget.video.videoUrl,
      ...widget.liveFallbackUrls.where(
        (u) => u.isNotEmpty && u != widget.video.videoUrl,
      ),
    ];
    _liveUrlIndex = 0;
    // Tightened on first [_startPlayback] from the user preference + API hint.
    _liveHeightCap = 360;

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeRight,
      DeviceOrientation.landscapeLeft,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    if (widget.isLive) {
      unawaited(WakelockPlus.enable());
    }

    // VOD: large buffer. Live: modest buffer so slow nets can fill without
    // drifting minutes behind the live edge.
    _player = Player(
      configuration: PlayerConfiguration(
        bufferSize: widget.isLive ? 8 * 1024 * 1024 : 32 * 1024 * 1024,
      ),
    );

    _videoController = VideoController(_player);

    _bufferingSub = _player.stream.buffering.listen((buffering) {
      if (!mounted || _isClosing) return;
      if (widget.isLive) {
        _liveBuffering = buffering;
        if (buffering) {
          _liveBufferingSince ??= DateTime.now();
        } else {
          _liveBufferingSince = null;
        }
        // Live HLS often reports buffering=true forever even while frames play.
        // Once started, only cover UI while reconnecting / stepping quality.
        if (_playbackStarted && !_isReconnecting && !_loweringQuality) {
          return;
        }
      }
      setState(() => _isBuffering = buffering);
    });

    _playingSub = _player.stream.playing.listen((playing) {
      if (!mounted || _isClosing) return;
      if (playing) {
        setState(() {
          _playbackStarted = true;
          _isBuffering = false;
          _isReconnecting = false;
          _loweringQuality = false;
        });
        _liveBufferingSince = null;
      }
    });

    _positionSub = _player.stream.position.listen((pos) {
      if (_isClosing) return;
      // Live: first progressing position means we have content — drop spinner.
      if (widget.isLive && !_playbackStarted && pos.inMilliseconds > 0) {
        setState(() {
          _playbackStarted = true;
          _isBuffering = false;
        });
        _lastLivePositionMs = pos.inMilliseconds;
        return;
      }
      if (widget.isLive) {
        _lastLivePositionMs = pos.inMilliseconds;
        return;
      }
      if (!_resumeApplied &&
          widget.resumeSeconds != null &&
          widget.resumeSeconds! > 15 &&
          pos.inMilliseconds > 0) {
        _resumeApplied = true;
        _player.seek(Duration(seconds: widget.resumeSeconds!));
      }
    });

    if (widget.isLive) {
      _errorSub = _player.stream.error.listen((_) {
        if (_isClosing || !_playbackStarted) return;
        unawaited(_handleLiveStallOrError(fromError: true));
      });
      _stallWatchTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        _checkLiveStall();
      });
    }

    if (!widget.isLive) {
      _historyTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        _persistWatchProgress(force: false);
      });
    }

    _startPlayback();
  }

  Future<void> _startPlayback({bool isReconnect = false}) async {
    if (!isReconnect) {
      _reconnectAttempts = 0;
      _liveUrlIndex = 0;
    }

    String playUrl = widget.video.videoUrl;
    if (widget.isLive && _livePlayUrls.isNotEmpty) {
      final idx = _liveUrlIndex.clamp(0, _livePlayUrls.length - 1);
      playUrl = _livePlayUrls[idx];
    }

    if (!isReconnect) {
      _playbackStarted = false;
    }

    if (mounted && !_isClosing) {
      setState(() {
        _isBuffering = true;
        _error = null;
      });
    }

    // Live streams are always online — never prefer an offline pack.
    if (!widget.isLive) {
      final offlineUri = await DownloadService().offlinePlayUri(widget.video.id);
      if (_isClosing) return;
      if (offlineUri != null) {
        playUrl = offlineUri;
      }
    }

    final isLocal =
        playUrl.startsWith('file://') ||
        (!playUrl.startsWith('http://') &&
            !playUrl.startsWith('https://') &&
            playUrl.contains(Platform.pathSeparator));

    // Online HLS (including Live TV): lock to Profile quality preference.
    // Live uses a lower Auto cap + optional recovery height step-down.
    if (!isLocal) {
      await ref.read(videoQualityProvider.notifier).ready;
      if (_isClosing) return;
      final quality = ref.read(videoQualityProvider);
      try {
        if (widget.isLive) {
          if (!isReconnect) {
            // Fresh start: honor user preference (Live Auto → 360) + API hint.
            _liveHeightCap = quality.effectiveTargetHeight(
              isLive: true,
              maxHeightCap: widget.suggestedMaxHeight,
            );
          }
          playUrl = await HlsQualityResolver(liveTimeouts: true).resolve(
            playUrl: playUrl,
            preference: quality,
            streams: widget.video.streams,
            isLive: true,
            maxHeightCap: _liveHeightCap,
          );
        } else {
          playUrl = await HlsQualityResolver().resolve(
            playUrl: playUrl,
            preference: quality,
            streams: widget.video.streams,
          );
        }
      } catch (_) {
        if (widget.isLive) {
          if (!mounted || _isClosing) return;
          await _attemptLiveQualityStepDown(thenMirror: true);
          return;
        }
      }
      if (_isClosing) return;
    }

    if (playUrl.isEmpty) {
      if (!mounted || _isClosing) return;
      setState(() {
        _error = widget.isLive
            ? 'This live channel has no playable stream URL.'
            : 'No playable video URL found for this title.';
        _isReconnecting = false;
        _loweringQuality = false;
      });
      return;
    }

    try {
      if (!isLocal) {
        final platform = _player.platform;
        if (platform is NativePlayer) {
          if (widget.isLive) {
            // Slow-net friendly live profile: enough cache to start, not so
            // large that we lag minutes behind the edge.
            await platform.setProperty('cache', 'yes');
            if (_isClosing) return;
            await platform.setProperty('demuxer-max-bytes', '12MiB');
            if (_isClosing) return;
            await platform.setProperty('demuxer-max-back-bytes', '4MiB');
            if (_isClosing) return;
            await platform.setProperty('demuxer-readahead-secs', '6');
            if (_isClosing) return;
            await platform.setProperty('cache-secs', '8');
            if (_isClosing) return;
            await platform.setProperty('network-timeout', '60');
            if (_isClosing) return;
            // Warm a few more segments so slow devices can fill before edge.
            await platform.setProperty(
              'demuxer-lavf-o',
              'live_start_index=-5',
            );
            if (_isClosing) return;
            if (ApiEndpoints.isHlsUrl(playUrl)) {
              // Variant is already pinned by HlsQualityResolver — do not force
              // max bitrate (that re-opens ABR race / high-bitrate stalls).
              await platform.setProperty('hls-bitrate', 'no');
            }
          } else {
            await platform.setProperty('cache', 'yes');
            if (_isClosing) return;
            // Steady readahead — large enough for smooth play, small enough to
            // avoid multi-second stalls while filling an oversized buffer.
            await platform.setProperty('demuxer-max-bytes', '64MiB');
            if (_isClosing) return;
            await platform.setProperty('demuxer-readahead-secs', '20');
            if (_isClosing) return;
            await platform.setProperty('cache-secs', '20');
            if (_isClosing) return;
            await platform.setProperty('network-timeout', '60');
            if (_isClosing) return;
            if (ApiEndpoints.isHlsUrl(playUrl)) {
              await platform.setProperty('hls-bitrate', 'max');
            }
          }
        }
      }

      if (_isClosing) return;
      await _player.open(Media(playUrl), play: false);
      if (_isClosing) {
        unawaited(_player.stop());
        return;
      }
      await _player.play();
      if (_isClosing) {
        unawaited(_player.stop());
        return;
      }
      if (mounted && !_isClosing) {
        setState(() {
          _error = null;
          _isReconnecting = false;
          // Don't clear buffering yet for live — wait for playing/position.
          if (!widget.isLive) {
            _isBuffering = false;
            _reconnectAttempts = 0;
          }
        });
      }
      // Mark that user started watching (VOD only).
      if (!widget.isLive) {
        unawaited(_persistWatchProgress(force: true, minSeconds: 1));
      }
    } catch (e) {
      if (!mounted || _isClosing) return;
      if (widget.isLive) {
        await _attemptLiveQualityStepDown(thenMirror: true);
        return;
      }
      setState(() {
        _error = 'Unable to start playback. Please try again.';
        _isReconnecting = false;
      });
    }
  }

  void _checkLiveStall() {
    if (_isClosing || !mounted || !widget.isLive) return;
    if (!_playbackStarted || _liveRecoveryInFlight || _isReconnecting) return;
    if (!_liveBuffering) return;

    final since = _liveBufferingSince;
    if (since == null) return;
    if (DateTime.now().difference(since) < const Duration(seconds: 8)) {
      return;
    }

    // Position must not be advancing while buffering.
    final pos = _player.state.position.inMilliseconds;
    if (_lastLivePositionMs >= 0 &&
        (pos - _lastLivePositionMs).abs() > 500) {
      _lastLivePositionMs = pos;
      _liveBufferingSince = DateTime.now();
      return;
    }

    unawaited(_handleLiveStallOrError(fromError: false));
  }

  Future<void> _handleLiveStallOrError({required bool fromError}) async {
    if (_isClosing || !mounted || !widget.isLive) return;
    if (_liveRecoveryInFlight) return;
    await _attemptLiveQualityStepDown(thenMirror: true);
  }

  /// Step live height down (360→240→140→lowest), then mirror reconnect.
  Future<void> _attemptLiveQualityStepDown({
    required bool thenMirror,
  }) async {
    if (_isClosing || !mounted) return;
    if (_liveRecoveryInFlight) return;
    _liveRecoveryInFlight = true;

    try {
      if (_liveQualitySteps < _maxLiveQualitySteps && _liveHeightCap > 140) {
        final next = _nextLiveHeightCap(_liveHeightCap);
        if (next < _liveHeightCap) {
          _liveQualitySteps++;
          _liveHeightCap = next;
          if (mounted && !_isClosing) {
            setState(() {
              _error = null;
              _loweringQuality = true;
              _isReconnecting = true;
              _isBuffering = true;
              _playbackStarted = false;
            });
          }
          await Future<void>.delayed(const Duration(milliseconds: 350));
          if (_isClosing || !mounted) return;
          // Release lock before reopen so start-failure can step again.
          _liveRecoveryInFlight = false;
          await _startPlayback(isReconnect: true);
          return;
        }
      }

      // Already at floor (or step exhausted) — try lowest variant once, then mirrors.
      if (_liveQualitySteps < _maxLiveQualitySteps) {
        _liveQualitySteps++;
        _liveHeightCap = 140;
        if (mounted && !_isClosing) {
          setState(() {
            _error = null;
            _loweringQuality = true;
            _isReconnecting = true;
            _isBuffering = true;
            _playbackStarted = false;
          });
        }
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (_isClosing || !mounted) return;
        _liveRecoveryInFlight = false;
        await _startPlaybackWithLowestVariant();
        return;
      }

      if (thenMirror) {
        _liveRecoveryInFlight = false;
        await _attemptReconnect();
      } else if (mounted && !_isClosing) {
        setState(() {
          _error = 'Channel temporarily unavailable. Please try again.';
          _isReconnecting = false;
          _loweringQuality = false;
        });
      }
    } finally {
      _liveRecoveryInFlight = false;
    }
  }

  int _nextLiveHeightCap(int current) {
    const ladder = [1080, 720, 480, 360, 240, 140];
    for (final h in ladder) {
      if (h < current) return h;
    }
    return 140;
  }

  Future<void> _startPlaybackWithLowestVariant() async {
    if (_isClosing || !mounted) return;

    String playUrl = widget.video.videoUrl;
    if (_livePlayUrls.isNotEmpty) {
      final idx = _liveUrlIndex.clamp(0, _livePlayUrls.length - 1);
      playUrl = _livePlayUrls[idx];
    }

    try {
      playUrl = await HlsQualityResolver(liveTimeouts: true)
          .resolveLowest(playUrl);
    } catch (_) {
      await _attemptReconnect();
      return;
    }

    if (_isClosing || !mounted) return;

    try {
      final platform = _player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty('cache', 'yes');
        if (_isClosing) return;
        await platform.setProperty('demuxer-max-bytes', '12MiB');
        if (_isClosing) return;
        await platform.setProperty('demuxer-max-back-bytes', '4MiB');
        if (_isClosing) return;
        await platform.setProperty('demuxer-readahead-secs', '6');
        if (_isClosing) return;
        await platform.setProperty('cache-secs', '8');
        if (_isClosing) return;
        await platform.setProperty('network-timeout', '60');
        if (_isClosing) return;
        await platform.setProperty('demuxer-lavf-o', 'live_start_index=-5');
        if (_isClosing) return;
        if (ApiEndpoints.isHlsUrl(playUrl)) {
          await platform.setProperty('hls-bitrate', 'no');
        }
      }

      if (_isClosing) return;
      await _player.open(Media(playUrl), play: false);
      if (_isClosing) {
        unawaited(_player.stop());
        return;
      }
      await _player.play();
      if (mounted && !_isClosing) {
        setState(() {
          _error = null;
          _isReconnecting = false;
        });
      }
    } catch (_) {
      if (!mounted || _isClosing) return;
      await _attemptReconnect();
    }
  }

  Future<void> _attemptReconnect() async {
    if (_isClosing || !mounted) return;

    // Prefer the next mirror before retrying the same URL again.
    if (_liveUrlIndex < _livePlayUrls.length - 1) {
      _liveUrlIndex++;
      setState(() {
        _error = null;
        _isReconnecting = true;
        _isBuffering = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (_isClosing || !mounted) return;
      await _startPlayback(isReconnect: true);
      return;
    }

    if (_reconnectAttempts < _maxReconnectAttempts) {
      _reconnectAttempts++;
      _liveUrlIndex = 0; // cycle mirrors again
      setState(() {
        _error = null;
        _isReconnecting = true;
        _isBuffering = true;
      });
      final delay = Duration(seconds: _reconnectAttempts);
      await Future<void>.delayed(delay);
      if (_isClosing || !mounted) return;
      await _startPlayback(isReconnect: true);
      return;
    }

    setState(() {
      _error = 'Channel temporarily unavailable. Please try again.';
      _isReconnecting = false;
      _loweringQuality = false;
    });
  }

  Future<void> _manualRetry() async {
    if (_isClosing) return;
    setState(() {
      _error = null;
      _isReconnecting = false;
      _loweringQuality = false;
      _isBuffering = true;
      _reconnectAttempts = 0;
      _liveUrlIndex = 0;
      _liveQualitySteps = 0;
      _liveRecoveryInFlight = false;
      _liveBufferingSince = null;
    });
    final quality = ref.read(videoQualityProvider);
    _liveHeightCap = quality.effectiveTargetHeight(
      isLive: true,
      maxHeightCap: widget.suggestedMaxHeight,
    );
    await _startPlayback();
  }

  Future<void> _showLiveQualityPicker() async {
    if (_isClosing || !mounted) return;
    final current = ref.read(videoQualityProvider);

    final selected = await showModalBottomSheet<VideoQualityPreference>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  'Live quality',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Live Auto starts at 360p for weak networks, then you can raise quality. Same preference is shared with VOD on this device.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              ...VideoQualityPreference.selectable.map((q) {
                final selectedNow = q == current;
                return ListTile(
                  title: Text(
                    q.liveLabel,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight:
                          selectedNow ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  trailing: selectedNow
                      ? const Icon(Icons.check, color: Colors.white)
                      : null,
                  onTap: () => Navigator.pop(sheetContext, q),
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (selected == null || _isClosing || !mounted) return;
    if (selected == current) return;

    await ref.read(videoQualityProvider.notifier).setQuality(selected);
    if (_isClosing || !mounted) return;
    _liveHeightCap = selected.effectiveTargetHeight(
      isLive: true,
      maxHeightCap: widget.suggestedMaxHeight,
    );
    _liveQualitySteps = 0;
    await _manualRetry();
  }

  int get _historyVideoId {
    final seriesId = widget.seriesVideoId;
    if (seriesId != null && seriesId > 0) return seriesId;
    return widget.video.id;
  }

  int? get _historyEpisodeId {
    final ep = widget.episodeId;
    if (ep != null && ep > 0) return ep;
    return null;
  }

  Map<String, dynamic> _historyVideoJson() {
    return {
      'id': _historyVideoId,
      'category_id': widget.video.categoryId,
      'title': widget.video.title,
      'description': widget.video.description,
      'thumbnail_path': widget.video.thumbnailPath,
      'video_type': _historyEpisodeId != null ? 'episode' : widget.video.videoType,
      'video_url': widget.video.videoUrl,
      'duration': widget.video.duration,
      'is_featured': widget.video.isFeatured,
      'is_active': widget.video.isActive,
      'streams': const [],
    };
  }

  Future<void> _persistWatchProgress({
    required bool force,
    int minSeconds = 5,
  }) async {
    if (_isClosing || widget.isLive) return;
    if (!_authenticated) return;
    if (_historyVideoId <= 0) return;

    final seconds = _player.state.position.inSeconds;
    if (seconds < minSeconds) return;
    if (!force &&
        (_lastSavedSeconds >= 0 && (seconds - _lastSavedSeconds).abs() < 10)) {
      return;
    }

    _lastSavedSeconds = seconds;

    // Keep Profile watch history in sync immediately (last 24h window).
    if (mounted && !_isClosing) {
      ref.read(userDataProvider.notifier).upsertWatchHistory(
            videoId: _historyVideoId,
            episodeId: _historyEpisodeId,
            positionSeconds: seconds,
            videoJson: _historyVideoJson(),
          );
    }

    try {
      await _mediaService.saveWatchPosition(
        videoId: _historyVideoId,
        episodeId: _historyEpisodeId,
        positionSeconds: seconds,
      );
    } catch (_) {
      // History sync should never interrupt playback
    }
  }

  /// Handles both the on-screen back arrow and the system/hardware back
  /// button. Shows an interstitial when available, then pops.
  void _handleBack() {
    if (_isClosing) return;
    AdsService.instance.showInterstitial(
      onDone: () {
        if (_isClosing) return;
        _isClosing = true;
        if (mounted) {
          Navigator.of(context).pop();
        }
      },
    );
  }

  @override
  void dispose() {
    _isClosing = true;
    _historyTimer?.cancel();
    _stallWatchTimer?.cancel();
    _bufferingSub?.cancel();
    _playingSub?.cancel();
    _positionSub?.cancel();
    _errorSub?.cancel();
    if (widget.isLive) {
      unawaited(WakelockPlus.disable());
    }

    final seconds = _player.state.position.inSeconds;
    final historyVideoId = _historyVideoId;
    final historyEpisodeId = _historyEpisodeId;
    final historyJson = _historyVideoJson();

    // Restore orientation/system UI FIRST. If player teardown below throws,
    // navigation back to the previous screen must never get stuck in
    // landscape/immersive mode.
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    // Stop playback immediately so audio/video never survives this screen,
    // then dispose the native player. Both must never throw and block the
    // navigation pop that is already underway.
    try {
      _player.stop();
    } catch (_) {}
    try {
      _player.dispose();
    } catch (_) {
      // Native player teardown errors must never block screen navigation.
    }

    if (!widget.isLive && _authenticated && historyVideoId > 0 && seconds >= 5) {
      // Update local history while ref is still valid (before super.dispose).
      try {
        ref.read(userDataProvider.notifier).upsertWatchHistory(
              videoId: historyVideoId,
              episodeId: historyEpisodeId,
              positionSeconds: seconds,
              videoJson: historyJson,
            );
      } catch (_) {}

      unawaited(
        _mediaService.saveWatchPosition(
          videoId: historyVideoId,
          episodeId: historyEpisodeId,
          positionSeconds: seconds,
        ),
      );
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _handleBack();
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline,
                    color: AppColors.errorRed,
                    size: 48,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  const SizedBox(height: 24),
                  if (widget.isLive) ...[
                    TextButton(
                      onPressed: _manualRetry,
                      child: const Text(
                        'Retry Connection',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextButton(
                    onPressed: _handleBack,
                    child: const Text(
                      'Go Back',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Live: fill the screen. VOD: keep 16:9 letterbox in the center.
            if (widget.isLive)
              Video(controller: _videoController, controls: NoVideoControls)
            else
              Center(
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Video(
                    controller: _videoController,
                    controls: NoVideoControls,
                  ),
                ),
              ),
            NetflixControlsWidget(
              player: _player,
              isSeries: !widget.isLive && widget.video.videoType == 'series',
              isLive: widget.isLive,
              title: widget.isLive ? widget.video.title : null,
              qualityLabel: widget.isLive
                  ? ref.watch(videoQualityProvider).liveLabel
                  : null,
              onBack: _handleBack,
              onQualityTap: widget.isLive ? _showLiveQualityPicker : null,
              isFavorite: widget.isLive &&
                  ref
                      .watch(userDataProvider)
                      .isFavoriteLiveChannel(widget.video.id),
              onFavoriteTap: widget.isLive
                  ? () async {
                      if (!_authenticated) return;
                      final meta = widget.liveChannel;
                      await ref
                          .read(userDataProvider.notifier)
                          .toggleLiveFavorite(
                            liveChannelId: widget.video.id,
                            channelJson: meta?.toListingJson() ??
                                {
                                  'id': widget.video.id,
                                  'name': widget.video.title,
                                  'slug': '',
                                  'category': '',
                                  'logo_path': widget.video.thumbnailPath,
                                  'is_active': true,
                                  'is_featured': widget.video.isFeatured,
                                  'source_type': 'hls',
                                },
                          );
                    }
                  : null,
            ),
            if ((_isBuffering && !_playbackStarted) ||
                _isReconnecting ||
                _loweringQuality)
              ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: Colors.white),
                      if (_loweringQuality) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Slow connection — lowering quality… (${_liveHeightCap}p)',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ] else if (_isReconnecting) ...[
                        const SizedBox(height: 12),
                        Text(
                          widget.isLive && _livePlayUrls.length > 1
                              ? 'Reconnecting… mirror ${_liveUrlIndex + 1}/${_livePlayUrls.length}'
                              : 'Reconnecting… ($_reconnectAttempts/$_maxReconnectAttempts)',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ] else if (widget.isLive) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Starting live stream…',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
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
