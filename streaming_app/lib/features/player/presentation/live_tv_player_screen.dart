import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/video_quality_preference.dart';
import '../../../core/providers/subscription_provider.dart';
import '../../../core/providers/video_quality_provider.dart';
import '../../../core/subscription/subscription_access.dart';
import '../../../models/live_channel_model.dart';

/// Live TV player backed by ExoPlayer (Android) / AVPlayer (iOS).
///
/// Live TV deliberately does **not** use the media_kit player that VOD uses.
/// media_kit wraps mpv, whose FFmpeg HLS demuxer exposes renditions as separate
/// tracks and cannot switch between them mid-stream, so it has no adaptive
/// bitrate at all. A pinned rendition on a weak connection can only stall, which
/// is why live playback used to sit on a spinner or reconnect in a loop.
///
/// ExoPlayer/AVPlayer implement real ABR, so we hand this player a *ladder*
/// (the backend's capped master playlist) and let it drop and climb renditions
/// on its own. There is no quality step-down logic here by design — the player
/// adapts faster and far more smoothly than we could from Dart.
class LiveTvPlayerScreen extends ConsumerStatefulWidget {
  const LiveTvPlayerScreen({
    super.key,
    required this.channel,
    required this.playback,
  });

  final LiveChannelModel channel;
  final LivePlaybackDescriptor playback;

  @override
  ConsumerState<LiveTvPlayerScreen> createState() => _LiveTvPlayerScreenState();
}

class _LiveTvPlayerScreenState extends ConsumerState<LiveTvPlayerScreen> {
  VideoPlayerController? _controller;
  Timer? _hideControlsTimer;

  String? _error;
  bool _controlsVisible = true;
  bool _isClosing = false;

  /// Candidate URLs for the current quality: capped ladder first, then the raw
  /// upstream mirrors as a safety net if the ladder cannot be fetched.
  List<String> _sources = const [];
  int _sourceIndex = 0;

  int _retries = 0;
  static const int _maxRetries = 3;

  @override
  void initState() {
    super.initState();

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeRight,
      DeviceOrientation.landscapeLeft,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();

    _open();
    _scheduleHideControls();
  }

  @override
  void dispose() {
    _isClosing = true;
    _hideControlsTimer?.cancel();
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_onPlayerState);
    controller?.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  List<String> _buildSources(VideoQualityPreference quality) {
    final sources = <String>[];
    final maxCap = ref.read(subscriptionProvider).maxHeightCap;
    final ladderCap = quality.liveLadderCapHeight;
    final effectiveCap = ladderCap == null
        ? maxCap
        : (ladderCap > maxCap ? maxCap : ladderCap);

    final ladder = widget.playback.abrManifestFor(effectiveCap);
    if (ladder != null && ladder.isNotEmpty) sources.add(ladder);

    // Older backends (no abr_manifests) still work via the raw stream URLs.
    for (final url in widget.playback.playableUrls) {
      if (url.isNotEmpty && !sources.contains(url)) sources.add(url);
    }

    return sources;
  }

  Future<void> _open({bool keepSourceIndex = false}) async {
    if (_isClosing) return;

    final quality = ref.read(effectiveVideoQualityProvider);
    if (!keepSourceIndex) {
      _sources = _buildSources(quality);
      _sourceIndex = 0;
    }

    if (_sources.isEmpty) {
      setState(() => _error = 'This channel has no playable stream.');
      return;
    }

    final previous = _controller;
    _controller = null;
    previous?.removeListener(_onPlayerState);
    unawaited(previous?.dispose());

    if (mounted) setState(() => _error = null);

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(_sources[_sourceIndex]),
      formatHint: VideoFormat.hls,
      videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: false),
    );

    try {
      await controller.initialize();
      if (_isClosing || !mounted) {
        unawaited(controller.dispose());
        return;
      }

      controller.addListener(_onPlayerState);
      await controller.setLooping(false);
      await controller.play();

      if (_isClosing || !mounted) {
        unawaited(controller.dispose());
        return;
      }

      setState(() {
        _controller = controller;
        _error = null;
        _retries = 0;
      });
    } catch (_) {
      unawaited(controller.dispose());
      if (_isClosing || !mounted) return;
      await _fallback();
    }
  }

  /// Live streams recover by re-opening, never by lowering quality — ExoPlayer
  /// already handles bandwidth changes inside the ladder.
  Future<void> _fallback() async {
    if (_isClosing || !mounted) return;

    if (_sourceIndex < _sources.length - 1) {
      _sourceIndex++;
      await _open(keepSourceIndex: true);
      return;
    }

    if (_retries < _maxRetries) {
      _retries++;
      _sourceIndex = 0;
      await Future<void>.delayed(Duration(seconds: _retries));
      if (_isClosing || !mounted) return;
      await _open(keepSourceIndex: true);
      return;
    }

    if (!mounted) return;
    setState(() {
      _error = 'This channel is not responding. Please try again.';
    });
  }

  void _onPlayerState() {
    final controller = _controller;
    if (controller == null || _isClosing || !mounted) return;

    if (controller.value.hasError) {
      unawaited(_fallback());
      return;
    }

    // Keep the widget tree in sync with buffering / play state.
    setState(() {});
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _error == null) setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHideControls();
  }

  Future<void> _changeQuality(VideoQualityPreference quality) async {
    await ref.read(videoQualityProvider.notifier).setQuality(quality);
    if (!mounted || _isClosing) return;
    _retries = 0;
    await _open();
  }

  Future<void> _showQualitySheet() async {
    final current = ref.read(effectiveVideoQualityProvider);
    final maxCap = ref.read(subscriptionProvider).maxHeightCap;
    final entitlement = ref.read(subscriptionProvider).entitlement;

    final selected = await showModalBottomSheet<VideoQualityPreference>(
      context: context,
      backgroundColor: AppColors.secondaryBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Maximum quality',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Live TV always adapts below your choice to avoid buffering.',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ),
            ),
            for (final quality in VideoQualityPreference.selectable)
              SubscriptionQualityTile(
                quality: quality,
                maxHeightCap: maxCap,
                planMaxQuality: entitlement.maxQuality,
                planName: entitlement.planName,
                isSelected: quality == current,
                label: quality.liveLabel,
                onSelectUnlocked: () => Navigator.of(sheetContext).pop(quality),
                onLockedTap: () {
                  Navigator.of(sheetContext).pop();
                  showQualityUpgradeDialog(
                    context,
                    requestedQuality: quality,
                    planMaxQuality: entitlement.maxQuality,
                    planName: entitlement.planName,
                  );
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (selected != null &&
        selected != current &&
        !qualityExceedsPlan(selected, maxCap)) {
      await _changeQuality(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;
    final buffering = ready && controller.value.isBuffering;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _toggleControls,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (ready)
              Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
              ),

            if (!ready && _error == null)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),

            if (buffering)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),

            if (_error != null) _buildError(),

            if (_controlsVisible && _error == null) _buildControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, color: Colors.white54, size: 42),
              const SizedBox(height: 14),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text(
                      'Back',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentRed,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      _retries = 0;
                      unawaited(_open());
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls() {
    final quality = ref.watch(effectiveVideoQualityProvider);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.7),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.7),
          ],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Text(
                    widget.channel.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentRed,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _showQualitySheet,
                  icon: const Icon(
                    Icons.high_quality_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                  label: Text(
                    quality == VideoQualityPreference.auto
                        ? 'Auto'
                        : quality.label,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
            const Spacer(),
            if (widget.channel.currentProgram != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Now: ${widget.channel.currentProgram}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
