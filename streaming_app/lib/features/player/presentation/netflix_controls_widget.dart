import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../../../core/constants/app_colors.dart';

enum _VerticalGestureSide { none, brightness, volume }

class NetflixControlsWidget extends StatefulWidget {
  final Player player;
  final bool isSeries;
  final bool isLive;
  final String? title;
  final String? qualityLabel;
  final VoidCallback? onBack;
  final VoidCallback? onQualityTap;
  final VoidCallback? onFavoriteTap;
  final bool isFavorite;

  const NetflixControlsWidget({
    super.key,
    required this.player,
    this.isSeries = false,
    this.isLive = false,
    this.title,
    this.qualityLabel,
    this.onBack,
    this.onQualityTap,
    this.onFavoriteTap,
    this.isFavorite = false,
  });

  @override
  State<NetflixControlsWidget> createState() => _NetflixControlsWidgetState();
}

class _NetflixControlsWidgetState extends State<NetflixControlsWidget> {
  bool _controlsVisible = true;
  bool _isLocked = false;
  Timer? _hideTimer;

  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  bool _showForwardIndicator = false;
  bool _showRewindIndicator = false;
  Timer? _forwardTimer;
  Timer? _rewindTimer;

  // Netflix-style brightness / volume vertical gestures
  _VerticalGestureSide _gestureSide = _VerticalGestureSide.none;
  double _brightness = 0.5;
  double _volume = 0.5; // 0.0 – 1.0 mapped from player 0–100
  bool _showBrightnessHud = false;
  bool _showVolumeHud = false;
  Timer? _brightnessHudTimer;
  Timer? _volumeHudTimer;
  bool _draggingVertical = false;

  final List<StreamSubscription> _subscriptions = [];

  @override
  void initState() {
    super.initState();
    _startHideTimer();
    _initBrightnessAndVolume();

    _subscriptions.addAll([
      widget.player.stream.playing.listen((playing) {
        if (mounted) setState(() => _isPlaying = playing);
      }),
      widget.player.stream.position.listen((pos) {
        if (mounted) setState(() => _position = pos);
      }),
      widget.player.stream.duration.listen((dur) {
        if (mounted) setState(() => _duration = dur);
      }),
      widget.player.stream.volume.listen((vol) {
        if (mounted && !_draggingVertical) {
          setState(() => _volume = (vol / 100.0).clamp(0.0, 1.0));
        }
      }),
    ]);
  }

  Future<void> _initBrightnessAndVolume() async {
    try {
      final current = await ScreenBrightness.instance.application;
      if (mounted) setState(() => _brightness = current.clamp(0.0, 1.0));
    } catch (_) {
      try {
        final system = await ScreenBrightness.instance.system;
        if (mounted) setState(() => _brightness = system.clamp(0.0, 1.0));
      } catch (_) {}
    }

    final playerVol = widget.player.state.volume;
    if (mounted) {
      setState(() => _volume = (playerVol / 100.0).clamp(0.0, 1.0));
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _forwardTimer?.cancel();
    _rewindTimer?.cancel();
    _brightnessHudTimer?.cancel();
    _volumeHudTimer?.cancel();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    // Restore system brightness when leaving the player
    try {
      ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
    super.dispose();
  }

  void _triggerSeekForward() {
    if (widget.isLive) return;
    widget.player.seek(_position + const Duration(seconds: 10));
    setState(() => _showForwardIndicator = true);
    _forwardTimer?.cancel();
    _forwardTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _showForwardIndicator = false);
    });
  }

  void _triggerSeekRewind() {
    if (widget.isLive) return;
    widget.player.seek(_position - const Duration(seconds: 10));
    setState(() => _showRewindIndicator = true);
    _rewindTimer?.cancel();
    _rewindTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _showRewindIndicator = false);
    });
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isPlaying && !_draggingVertical) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    if (_draggingVertical) return;
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _startHideTimer();
  }

  void _onVerticalDragStart(DragStartDetails details) {
    if (_isLocked) return;

    final width = MediaQuery.sizeOf(context).width;
    final dx = details.globalPosition.dx;

    // Left half → brightness, right half → volume (Netflix-style)
    if (dx <= width * 0.5) {
      _gestureSide = _VerticalGestureSide.brightness;
      _draggingVertical = true;
      _brightnessHudTimer?.cancel();
      setState(() {
        _showBrightnessHud = true;
        _showVolumeHud = false;
        _controlsVisible = false;
      });
    } else {
      _gestureSide = _VerticalGestureSide.volume;
      _draggingVertical = true;
      _volumeHudTimer?.cancel();
      setState(() {
        _showVolumeHud = true;
        _showBrightnessHud = false;
        _controlsVisible = false;
      });
    }
  }

  Future<void> _onVerticalDragUpdate(DragUpdateDetails details) async {
    if (_isLocked || _gestureSide == _VerticalGestureSide.none) return;

    final height = MediaQuery.sizeOf(context).height;
    // Full-screen swipe maps cleanly to 0–100% (Netflix feel)
    final delta = -details.delta.dy / (height * 0.55);

    if (_gestureSide == _VerticalGestureSide.brightness) {
      final next = (_brightness + delta).clamp(0.0, 1.0);
      setState(() {
        _brightness = next;
        _showBrightnessHud = true;
      });
      // Don't await — keeps the HUD bar updating in real time
      unawaited(() async {
        try {
          await ScreenBrightness.instance.setApplicationScreenBrightness(next);
        } catch (_) {}
      }());
      _brightnessHudTimer?.cancel();
    } else if (_gestureSide == _VerticalGestureSide.volume) {
      final next = (_volume + delta).clamp(0.0, 1.0);
      setState(() {
        _volume = next;
        _showVolumeHud = true;
      });
      unawaited(widget.player.setVolume(next * 100.0));
      _volumeHudTimer?.cancel();
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_gestureSide == _VerticalGestureSide.brightness) {
      _brightnessHudTimer?.cancel();
      _brightnessHudTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showBrightnessHud = false);
      });
    } else if (_gestureSide == _VerticalGestureSide.volume) {
      _volumeHudTimer?.cancel();
      _volumeHudTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showVolumeHud = false);
      });
    }

    _gestureSide = _VerticalGestureSide.none;
    _draggingVertical = false;
    _startHideTimer();
  }

  void _showSpeedSelection() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.secondaryBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text(
                    'Playback Speed',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ...[0.5, 0.75, 1.0, 1.25, 1.5, 2.0].map((speed) {
                  return ListTile(
                    title: Text(
                      '${speed}x',
                      style: const TextStyle(color: Colors.white),
                    ),
                    onTap: () {
                      widget.player.setRate(speed);
                      Navigator.pop(context);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    if (duration.inHours > 0) {
      return '${duration.inHours}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  IconData _brightnessIcon(double value) {
    if (value < 0.15) return Icons.wb_sunny_outlined;
    if (value < 0.55) return Icons.wb_sunny_outlined;
    return Icons.wb_sunny;
  }

  IconData _volumeIcon(double value) {
    if (value <= 0.001) return Icons.volume_off_rounded;
    if (value < 0.5) return Icons.volume_down_rounded;
    return Icons.volume_up_rounded;
  }

  /// Netflix-style brightness / volume meter (sun + thin white vertical bar).
  Widget _buildVerticalHud({
    required bool visible,
    required Alignment alignment,
    required IconData icon,
    required double value,
  }) {
    final clamped = value.clamp(0.0, 1.0);

    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 220),
        child: Align(
          alignment: alignment,
          child: Padding(
            padding: EdgeInsets.only(
              left: alignment == Alignment.centerLeft ? 22 : 0,
              right: alignment == Alignment.centerRight ? 22 : 0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 22),
                const SizedBox(height: 10),
                SizedBox(
                  height: 130,
                  width: 3,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(1.5),
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: Colors.white.withValues(alpha: 0.35)),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: clamped,
                            widthFactor: 1,
                            child: const ColoredBox(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _duration - _position;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      onDoubleTapDown: (details) {
        if (_isLocked || _draggingVertical || widget.isLive) return;
        final screenWidth = MediaQuery.sizeOf(context).width;
        if (details.globalPosition.dx < screenWidth / 2) {
          _triggerSeekRewind();
        } else {
          _triggerSeekForward();
        }
        setState(() => _controlsVisible = true);
        _startHideTimer();
      },
      onDoubleTap: () {},
      onVerticalDragStart: _onVerticalDragStart,
      onVerticalDragUpdate: (d) {
        _onVerticalDragUpdate(d);
      },
      onVerticalDragEnd: _onVerticalDragEnd,
      onVerticalDragCancel: () {
        _onVerticalDragEnd(DragEndDetails());
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedOpacity(
            opacity: _controlsVisible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 300),
            child: Container(
              color: Colors.black.withValues(alpha: 0.5),
              child: IgnorePointer(
                ignoring: !_controlsVisible,
                child: Stack(
                  children: [
                    if (_isLocked)
                      Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.lock_rounded,
                                color: Colors.white,
                                size: 48,
                              ),
                              onPressed: () {
                                setState(() => _isLocked = false);
                                _startHideTimer();
                              },
                            ),
                            const Text(
                              'Screen Locked',
                              style: TextStyle(color: Colors.white),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tap to Unlock',
                              style: TextStyle(
                                color: context.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  icon: const Icon(
                                    Icons.arrow_back,
                                    color: Colors.white,
                                    size: 28,
                                  ),
                                  onPressed: () {
                                    final onBack = widget.onBack;
                                    if (onBack != null) {
                                      onBack();
                                    } else {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                ),
                                if (widget.isLive) ...[
                                  if (widget.title != null)
                                    Expanded(
                                      child: Text(
                                        widget.title!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  Container(
                                    margin: const EdgeInsets.only(left: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.errorRed,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.circle,
                                          color: Colors.white,
                                          size: 6,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'LIVE',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (widget.onFavoriteTap != null)
                                    IconButton(
                                      tooltip: widget.isFavorite
                                          ? 'Remove from My List'
                                          : 'Add to My List',
                                      icon: Icon(
                                        widget.isFavorite
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: widget.isFavorite
                                            ? AppColors.errorRed
                                            : Colors.white,
                                      ),
                                      onPressed: widget.onFavoriteTap,
                                    ),
                                  if (widget.onQualityTap != null)
                                    IconButton(
                                      tooltip: 'Quality',
                                      onPressed: () {
                                        _startHideTimer();
                                        widget.onQualityTap!();
                                      },
                                      icon: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.high_quality_outlined,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                          if (widget.qualityLabel != null) ...[
                                            const SizedBox(width: 4),
                                            Text(
                                              widget.qualityLabel!,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                ] else
                                  Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.speed_rounded,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                      onPressed: () {
                                        _startHideTimer();
                                        _showSpeedSelection();
                                      },
                                    ),
                                    const SizedBox(width: 16),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.subtitles_outlined,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                      onPressed: () {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Subtitles coming soon!',
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (!widget.isLive) ...[
                              IconButton(
                                icon: const Icon(
                                  Icons.replay_10_rounded,
                                  color: Colors.white,
                                  size: 48,
                                ),
                                onPressed: () {
                                  widget.player.seek(
                                    _position - const Duration(seconds: 10),
                                  );
                                  _startHideTimer();
                                },
                              ),
                              const SizedBox(width: 48),
                            ],
                            IconButton(
                              icon: Icon(
                                _isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 72,
                              ),
                              onPressed: () {
                                widget.player.playOrPause();
                                _startHideTimer();
                              },
                            ),
                            if (!widget.isLive) ...[
                              const SizedBox(width: 48),
                              IconButton(
                                icon: const Icon(
                                  Icons.forward_10_rounded,
                                  color: Colors.white,
                                  size: 48,
                                ),
                                onPressed: () {
                                  widget.player.seek(
                                    _position + const Duration(seconds: 10),
                                  );
                                  _startHideTimer();
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!widget.isLive)
                                Row(
                                  children: [
                                    Text(
                                      _formatDuration(_position),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Expanded(
                                      child: SliderTheme(
                                        data: SliderThemeData(
                                          trackHeight: 4,
                                          activeTrackColor: AppColors.errorRed,
                                          inactiveTrackColor: Colors.white
                                              .withValues(alpha: 0.3),
                                          thumbColor: AppColors.errorRed,
                                          thumbShape:
                                              const RoundSliderThumbShape(
                                                enabledThumbRadius: 8,
                                              ),
                                          overlayShape:
                                              const RoundSliderOverlayShape(
                                                overlayRadius: 16,
                                              ),
                                        ),
                                        child: Slider(
                                          value: _position.inMilliseconds
                                              .toDouble()
                                              .clamp(
                                                0,
                                                _duration.inMilliseconds
                                                    .toDouble()
                                                    .clamp(1, double.infinity),
                                              ),
                                          min: 0,
                                          max:
                                              _duration.inMilliseconds
                                                      .toDouble() >
                                                  0
                                              ? _duration.inMilliseconds
                                                    .toDouble()
                                              : 1.0,
                                          onChanged: (value) {
                                            _startHideTimer();
                                            widget.player.seek(
                                              Duration(
                                                milliseconds: value.toInt(),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '-${_formatDuration(remaining > Duration.zero ? remaining : Duration.zero)}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.lock_open_rounded,
                                            color: Colors.white,
                                          ),
                                          onPressed: () =>
                                              setState(() => _isLocked = true),
                                        ),
                                        if (widget.isSeries) ...[
                                          const SizedBox(width: 16),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.playlist_play_rounded,
                                              color: Colors.white,
                                            ),
                                            onPressed: () {
                                              final onBack = widget.onBack;
                                              if (onBack != null) {
                                                onBack();
                                              } else {
                                                Navigator.of(context).pop();
                                              }
                                            },
                                          ),
                                          const Text(
                                            'Episodes',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (widget.isSeries)
                                      const Row(
                                        children: [
                                          Text(
                                            'Next Ep.',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          SizedBox(width: 8),
                                          Icon(
                                            Icons.skip_next_rounded,
                                            color: Colors.white,
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          if (!widget.isLive) _buildSeekIndicators(),

          // Brightness HUD — always visible with controls (Netflix-style)
          _buildVerticalHud(
            visible: (_controlsVisible && !_isLocked) || _showBrightnessHud,
            alignment: Alignment.centerLeft,
            icon: _brightnessIcon(_brightness),
            value: _brightness,
          ),

          // Volume HUD — right side while adjusting
          _buildVerticalHud(
            visible: _showVolumeHud,
            alignment: Alignment.centerRight,
            icon: _volumeIcon(_volume),
            value: _volume,
          ),
        ],
      ),
    );
  }

  Widget _buildSeekIndicators() {
    return Positioned.fill(
      child: Row(
        children: [
          Expanded(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _showRewindIndicator ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.black54, Colors.transparent],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fast_rewind_rounded,
                          color: Colors.white,
                          size: 48,
                        ),
                        SizedBox(height: 8),
                        Text(
                          '10 Seconds',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _showForwardIndicator ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, Colors.black54],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fast_forward_rounded,
                          color: Colors.white,
                          size: 48,
                        ),
                        SizedBox(height: 8),
                        Text(
                          '10 Seconds',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
