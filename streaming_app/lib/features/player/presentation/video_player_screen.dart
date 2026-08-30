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
import 'package:palm_tv/core/providers/watch_progress_provider.dart';
import 'package:palm_tv/core/providers/subscription_provider.dart';
import 'package:palm_tv/core/providers/video_quality_provider.dart';
import 'package:palm_tv/core/subscription/subscription_access.dart';
import 'package:palm_tv/core/models/live_playback_hints.dart';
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

  /// Backend hint (`suggested_max_height`) — soft-caps **Live Auto only**.
  /// Explicit Profile qualities (360p / 1080p) are never limited by this.
  final int? suggestedMaxHeight;

  /// Backend tuning for live buffer / stall recovery.
  final LivePlaybackHints livePlaybackHints;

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
    this.livePlaybackHints = const LivePlaybackHints(),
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
  bool _liveBuffering = false;
  bool _stabilizingStream = false;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 2;
  static const int _maxLiveQualitySteps = 3;
  static const int _stabilizeWatchdogSeconds = 12;
  int _liveQualitySteps = 0;
  int _liveUrlIndex = 0;
  late final List<String> _livePlayUrls;
  late int _liveHeightCap;
  late int _liveQualityFloor;
  late int _liveTargetHeight;
  bool _liveRecoveryInFlight = false;
  DateTime? _liveBufferingSince;
  DateTime? _lastLiveRecoveryAt;
  /// When the "stabilizing" overlay went up — watchdog escalates if it sticks.
  DateTime? _stabilizingSince;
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
    // Set on first [_startPlayback] after preference loads.
    _liveHeightCap = 360;
    _liveQualityFloor = 140;
    _liveTargetHeight = 360;

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeRight,
      DeviceOrientation.landscapeLeft,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    if (widget.isLive) {
      unawaited(WakelockPlus.enable());
    }

    // VOD: large buffer. Live: modest buffer — larger for HD so 720/1080 can fill.
    _player = Player(
      configuration: PlayerConfiguration(
        bufferSize: widget.isLive ? 24 * 1024 * 1024 : 32 * 1024 * 1024,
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
        if (_playbackStarted && !_stabilizingStream) {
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
          _stabilizingStream = false;
        });
        _stabilizingSince = null;
        _liveBufferingSince = null;
        _reconnectAttempts = 0;
      }
    });

    _positionSub = _player.stream.position.listen((pos) {
      if (_isClosing) return;
      // Live: first progressing position means we have content — drop spinner.
      if (widget.isLive) {
        // Frames are arriving — never leave an overlay covering live video.
        if (pos.inMilliseconds > 0 &&
            (!_playbackStarted || _isBuffering || _stabilizingStream)) {
          setState(() {
            _playbackStarted = true;
            _isBuffering = false;
            _stabilizingStream = false;
          });
          _stabilizingSince = null;
          _liveBufferingSince = null;
        }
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
        unawaited(_handleLiveStallOrError());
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
      final quality = ref.read(effectiveVideoQualityProvider);
      final planCap = ref.read(subscriptionMaxHeightCapProvider);
      try {
        if (widget.isLive) {
          if (!isReconnect) {
            _applyLiveQualityCaps(quality);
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
            maxHeightCap: planCap,
          );
        }
      } catch (_) {
        if (widget.isLive) {
          if (!mounted || _isClosing) return;
          await _attemptLiveRecovery();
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
        _stabilizingStream = false;
      });
      return;
    }

    try {
      if (!isLocal) {
        final platform = _player.platform;
        if (platform is NativePlayer) {
          if (widget.isLive) {
            final cacheSecs = widget.livePlaybackHints.bufferSecs;
            final hdLive = _liveHeightCap >= 720;
            await platform.setProperty('cache', 'yes');
            if (_isClosing) return;
            await platform.setProperty(
              'demuxer-max-bytes',
              hdLive ? '32MiB' : '20MiB',
            );
            if (_isClosing) return;
            await platform.setProperty(
              'demuxer-max-back-bytes',
              hdLive ? '10MiB' : '6MiB',
            );
            if (_isClosing) return;
            await platform.setProperty(
              'demuxer-readahead-secs',
              hdLive ? '14' : '10',
            );
            if (_isClosing) return;
            await platform.setProperty(
              'cache-secs',
              hdLive ? '${cacheSecs + 4}' : '$cacheSecs',
            );
            if (_isClosing) return;
            await platform.setProperty('network-timeout', '90');
            if (_isClosing) return;
            await platform.setProperty(
              'demuxer-lavf-o',
              'live_start_index=-8',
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
        await _attemptLiveRecovery();
        return;
      }
      setState(() {
        _error = 'Unable to start playback. Please try again.';
      });
    }
  }

  void _checkLiveStall() {
    if (_isClosing || !mounted || !widget.isLive) return;
    if (_liveRecoveryInFlight) return;

    final pos = _player.state.position.inMilliseconds;

    // Video is actually moving — clear any overlay and reset stall tracking.
    if (pos > 0 && pos != _lastLivePositionMs) {
      if (_stabilizingStream || _isBuffering) {
        setState(() {
          _playbackStarted = true;
          _stabilizingStream = false;
          _isBuffering = false;
        });
      }
      _stabilizingSince = null;
      _liveBufferingSince = null;
      _lastLivePositionMs = pos;
      return;
    }

    // Watchdog: a "stabilizing" reopen that never produced frames must escalate
    // instead of leaving the spinner up forever.
    final stabilizingSince = _stabilizingSince;
    if (_stabilizingStream && stabilizingSince != null) {
      final waited = DateTime.now().difference(stabilizingSince);
      if (waited >= Duration(seconds: _stabilizeWatchdogSeconds)) {
        _stabilizingSince = null;
        unawaited(_handleLiveStallOrError());
      }
      return;
    }
    if (_stabilizingStream) return;

    if (!_playbackStarted) return;
    if (_player.state.playing) {
      _liveBufferingSince = null;
      return;
    }
    if (!_liveBuffering) return;

    final since = _liveBufferingSince;
    if (since == null) return;
    final stallThreshold = Duration(
      seconds: widget.livePlaybackHints.stallRecoverySecs,
    );
    if (DateTime.now().difference(since) < stallThreshold) {
      return;
    }

    if (_lastLivePositionMs >= 0 &&
        (pos - _lastLivePositionMs).abs() > 500) {
      _lastLivePositionMs = pos;
      _liveBufferingSince = DateTime.now();
      return;
    }

    unawaited(_handleLiveStallOrError());
  }

  Future<void> _handleLiveStallOrError() async {
    if (_isClosing || !mounted || !widget.isLive) return;
    if (_liveRecoveryInFlight) return;
    await _attemptLiveRecovery();
  }

  void _markStabilizing() {
    _stabilizingSince = DateTime.now();
    if (mounted && !_isClosing) {
      setState(() {
        _error = null;
        _stabilizingStream = true;
        _isBuffering = true;
      });
    }
  }

  /// Gentle recovery: mirror → step down within the user's floor → soft retry.
  ///
  /// Never returns while leaving the stabilizing overlay up: every branch either
  /// reopens playback or surfaces an actionable error.
  Future<void> _attemptLiveRecovery() async {
    if (_isClosing || !mounted) return;
    if (_liveRecoveryInFlight) return;

    // Wait out the cooldown rather than dropping the request — silently
    // returning here is what previously froze the overlay.
    final last = _lastLiveRecoveryAt;
    final cooldown = Duration(
      seconds: widget.livePlaybackHints.recoveryCooldownSecs,
    );
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      if (elapsed < cooldown) {
        await Future<void>.delayed(cooldown - elapsed);
        if (_isClosing || !mounted || _liveRecoveryInFlight) return;
      }
    }

    _liveRecoveryInFlight = true;
    _lastLiveRecoveryAt = DateTime.now();

    try {
      // Mirrors keep the user's chosen quality — always try them first.
      if (_liveUrlIndex < _livePlayUrls.length - 1) {
        _liveUrlIndex++;
        _markStabilizing();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (_isClosing || !mounted) return;
        _liveRecoveryInFlight = false;
        await _startPlayback(isReconnect: true);
        return;
      }

      if (_liveHeightCap > _liveQualityFloor &&
          _liveQualitySteps < _maxLiveQualitySteps) {
        final next = _nextLiveHeightCap(_liveHeightCap);
        if (next < _liveHeightCap) {
          _liveQualitySteps++;
          _liveHeightCap = next;
          _liveUrlIndex = 0;
          _markStabilizing();
          await Future<void>.delayed(const Duration(milliseconds: 500));
          if (_isClosing || !mounted) return;
          _liveRecoveryInFlight = false;
          await _startPlayback(isReconnect: true);
          return;
        }
      }

      if (_reconnectAttempts < _maxReconnectAttempts) {
        _reconnectAttempts++;
        _liveUrlIndex = 0;
        _markStabilizing();
        await Future<void>.delayed(Duration(seconds: _reconnectAttempts));
        if (_isClosing || !mounted) return;
        _liveRecoveryInFlight = false;
        await _startPlayback(isReconnect: true);
        return;
      }

      if (mounted && !_isClosing) {
        _stabilizingSince = null;
        setState(() {
          _error =
              'This channel keeps buffering on your connection. Try Auto quality or tap Retry.';
          _stabilizingStream = false;
          _isBuffering = false;
        });
      }
    } finally {
      _liveRecoveryInFlight = false;
    }
  }

  int _nextLiveHeightCap(int current) {
    const ladder = [1080, 720, 480, 360, 240, 140];
    for (final h in ladder) {
      if (h < current && h >= _liveQualityFloor) return h;
    }
    return _liveQualityFloor;
  }

  void _applyLiveQualityCaps(VideoQualityPreference quality) {
    final planCap = ref.read(subscriptionProvider).maxHeightCap;
    final floors = widget.livePlaybackHints.recoveryFloorsByTarget;
    var target = quality.initialLiveHeightCap(
      suggestedMaxHeight: widget.suggestedMaxHeight,
    );
    if (target > planCap) {
      target = planCap;
    }
    _liveTargetHeight = target;
    _liveQualityFloor = quality.liveRecoveryFloorHeight(
      serverFloors: floors.isEmpty ? null : floors,
    );
    _liveHeightCap = _liveTargetHeight;
    if (_liveHeightCap < _liveQualityFloor) {
      _liveHeightCap = _liveQualityFloor;
    }
    if (_liveHeightCap > planCap) {
      _liveHeightCap = planCap;
    }
  }

  Future<void> _manualRetry() async {
    if (_isClosing) return;
    setState(() {
      _error = null;
      _stabilizingStream = false;
      _isBuffering = true;
      _reconnectAttempts = 0;
      _liveUrlIndex = 0;
      _liveQualitySteps = 0;
      _liveRecoveryInFlight = false;
      _liveBufferingSince = null;
      _lastLiveRecoveryAt = null;
    });
    _stabilizingSince = null;
    final quality = ref.read(effectiveVideoQualityProvider);
    _applyLiveQualityCaps(quality);
    _liveHeightCap = _liveTargetHeight;
    await _startPlayback();
  }

  Future<void> _showLiveQualityPicker() async {
    if (_isClosing || !mounted) return;
    final current = ref.read(effectiveVideoQualityProvider);
    final maxCap = ref.read(subscriptionProvider).maxHeightCap;
    final entitlement = ref.read(subscriptionProvider).entitlement;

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
                  '720p and 1080p start at your pick, then gently adapt on slow networks (not below 480p / 360p). Use Auto for maximum stability.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              for (final q in VideoQualityPreference.selectable)
                SubscriptionQualityTile(
                  quality: q,
                  maxHeightCap: maxCap,
                  planMaxQuality: entitlement.maxQuality,
                  planName: entitlement.planName,
                  isSelected: q == current,
                  label: q.liveLabel,
                  onSelectUnlocked: () => Navigator.pop(sheetContext, q),
                  onLockedTap: () {
                    Navigator.pop(sheetContext);
                    showQualityUpgradeDialog(
                      context,
                      requestedQuality: q,
                      planMaxQuality: entitlement.maxQuality,
                      planName: entitlement.planName,
                    );
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (selected == null || _isClosing || !mounted) return;
    if (selected == current) return;
    if (qualityExceedsPlan(selected, maxCap)) return;

    await ref.read(videoQualityProvider.notifier).setQuality(selected);
    if (_isClosing || !mounted) return;
    _applyLiveQualityCaps(ref.read(effectiveVideoQualityProvider));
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
    if (_historyVideoId <= 0) return;

    final seconds = _player.state.position.inSeconds;
    if (seconds < minSeconds) return;
    if (!force &&
        (_lastSavedSeconds >= 0 && (seconds - _lastSavedSeconds).abs() < 10)) {
      return;
    }

    _lastSavedSeconds = seconds;

    final durationSeconds = _player.state.duration.inSeconds > 0
        ? _player.state.duration.inSeconds
        : widget.video.duration;

    // Local continue-watching bar + resume dialog (works for guests too).
    if (mounted && !_isClosing) {
      unawaited(
        ref.read(watchProgressProvider.notifier).save(
              videoId: _historyVideoId,
              episodeId: _historyEpisodeId,
              positionSeconds: seconds,
              durationSeconds: durationSeconds,
            ),
      );
    }

    if (!_authenticated) return;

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
    final durationSeconds = _player.state.duration.inSeconds > 0
        ? _player.state.duration.inSeconds
        : widget.video.duration;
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

    if (!widget.isLive && historyVideoId > 0 && seconds >= 5) {
      try {
        unawaited(
          ref.read(watchProgressProvider.notifier).save(
                videoId: historyVideoId,
                episodeId: historyEpisodeId,
                positionSeconds: seconds,
                durationSeconds: durationSeconds,
              ),
        );
      } catch (_) {}

      if (_authenticated) {
        // Update Profile history while ref is still valid (before super.dispose).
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
                  ? ref.watch(effectiveVideoQualityProvider).liveLabel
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
            if ((_isBuffering && !_playbackStarted) || _stabilizingStream)
              ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: Colors.white),
                      if (_stabilizingStream) ...[
                        const SizedBox(height: 12),
                        Text(
                          _liveHeightCap < _liveTargetHeight
                              ? 'Weak connection — trying ${_liveHeightCap}p…'
                              : 'Reconnecting to live stream…',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                          textAlign: TextAlign.center,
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
