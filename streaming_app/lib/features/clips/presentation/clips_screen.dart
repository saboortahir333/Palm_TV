import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/ads/ads_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../ads/widgets/banner_ad_widget.dart';
import '../../home/provider/home_feed_provider.dart';
import '../../../models/video_model.dart';
import '../controller/clips_cache_proxy.dart';
import '../controller/clips_disk_cache.dart';
import '../controller/clips_media_prefetcher.dart';
import '../controller/clips_network_policy.dart';
import '../controller/clips_playback.dart';
import '../controller/clips_playback_telemetry.dart';
import '../controller/clips_reels_controller.dart';
import '../provider/clips_provider.dart';

/// Vertical reels feed — one ExoPlayer/AVPlayer instance, swapped per swipe
/// (same pattern as Instagram Reels / YouTube Shorts).
class ClipsScreen extends ConsumerStatefulWidget {
  const ClipsScreen({super.key});

  @override
  ConsumerState<ClipsScreen> createState() => _ClipsScreenState();
}

class _ClipsScreenState extends ConsumerState<ClipsScreen>
    with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  final ClipsPlaybackTelemetry _telemetry = ClipsPlaybackTelemetry();
  late final ClipsReelsController _reels =
      ClipsReelsController(telemetry: _telemetry);
  ClipsDiskCache? _diskCache;
  ClipsCacheProxy? _proxy;
  ClipsMediaPrefetcher? _prefetcher;
  final ClipsNetworkPolicy _network = ClipsNetworkPolicy();
  Future<void>? _cacheInit;
  StreamSubscription<ClipsNetworkTier>? _tierSubscription;
  ClipsNetworkTier _lastTier = ClipsNetworkTier.good;
  String? _activeRawUrl;

  int _currentIndex = 0;
  int _activateGeneration = 0;
  bool _activating = false;
  String? _activationError;
  int? _lastPageIndex;
  DateTime? _lastPageChangeTime;
  double _scrollVelocity = 0;

  @override
  void initState() {
    super.initState();
    ClipsPlayback.telemetry = _telemetry;
    WidgetsBinding.instance.addObserver(this);
    _reels.addListener(_onReelsChanged);
    _cacheInit = _initCacheStack();
    _network.startListening();
    _tierSubscription = _network.tierChanges.listen(_onConnectivityTierChanged);
    unawaited(_network.refresh().then((tier) => _lastTier = tier));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final clips = ref.read(clipsProvider).clips;
      if (clips.isNotEmpty) {
        _activateIndex(_currentIndex.clamp(0, clips.length - 1));
      }
    });
  }

  Future<void> _initCacheStack() async {
    _diskCache = await ClipsDiskCache.instance();
    _proxy = ClipsCacheProxy(_diskCache!);
    await _proxy!.start();
    _prefetcher = ClipsMediaPrefetcher(_diskCache!);
  }

  Future<void> _ensureCacheReady() async {
    await (_cacheInit ?? _initCacheStack());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reels.removeListener(_onReelsChanged);
    _telemetry.logSummaryReport();
    final tierSub = _tierSubscription;
    if (tierSub != null) unawaited(tierSub.cancel());
    _network.dispose();
    final proxy = _proxy;
    if (proxy != null) {
      unawaited(proxy.stop());
    }
    _reels.dispose();
    _pageController.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  void _onReelsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _reels.pause();
      WakelockPlus.disable();
    } else if (state == AppLifecycleState.resumed) {
      _activateIndex(_currentIndex, force: true);
    }
  }

  void _onConnectivityTierChanged(ClipsNetworkTier newTier) {
    final previous = _lastTier;
    _lastTier = newTier;
    if (_network.isDegradation(previous, newTier) && _activeRawUrl != null) {
      unawaited(_readaptActivePlayback(newTier));
    }
  }

  Future<void> _readaptActivePlayback(ClipsNetworkTier tier) async {
    if (!mounted || _activeRawUrl == null) return;
    final clips = ref.read(clipsProvider).clips;
    if (_currentIndex < 0 || _currentIndex >= clips.length) return;

    final video = clips[_currentIndex];
    if (video.isYoutube) return;

    final adapted = await _network.adaptPlayUrl(_activeRawUrl!, tier: tier);
    if (adapted == _activeRawUrl) return;

    await _ensureCacheReady();
    final proxyUri = _proxy!.playUri(adapted);
    final diskHit = _diskCache!.hasLeadIn(adapted);

    await _reels.activate(
      index: _currentIndex,
      playUri: proxyUri,
      tier: tier,
      force: true,
      diskCacheHit: diskHit,
      urlWarmed: diskHit,
      isHls: ApiEndpoints.isHlsUrl(adapted),
    );
    _activeRawUrl = adapted;
  }

  Future<void> _activateIndex(int index, {bool force = false}) async {
    final clips = ref.read(clipsProvider).clips;
    if (index < 0 || index >= clips.length) return;

    final video = clips[index];
    final generation = ++_activateGeneration;

    _activating = true;
    _activationError = null;
    if (mounted) setState(() {});

    await _ensureCacheReady();
    if (generation != _activateGeneration) return;

    final tier = await _network.refresh();
    if (generation != _activateGeneration) return;

    unawaited(_prefetchAdjacent(index, velocity: _scrollVelocity, tier: tier));
    unawaited(_preloadControllerSlots(index, tier: tier));

    try {
      if (video.isYoutube) {
        await _reels.pause();
        await WakelockPlus.enable();
        return;
      }

      final media = ref.read(mediaServiceProvider);
      final rawUrl = await ClipsPlayback.resolveUrl(video, media);
      if (generation != _activateGeneration) return;

      if (rawUrl == null || rawUrl.isEmpty) {
        _activationError = 'No playable URL for this clip';
        return;
      }

      final playUrl = await _network.adaptPlayUrl(rawUrl, tier: tier);
      final diskHit = _diskCache!.hasLeadIn(playUrl);
      final warmed = _prefetcher!.isWarmed(playUrl) || diskHit;
      final proxyUri = _proxy!.playUri(playUrl);
      final isHls = ApiEndpoints.isHlsUrl(playUrl);

      _activeRawUrl = playUrl;

      await _reels.activate(
        index: index,
        playUri: proxyUri,
        tier: tier,
        force: force,
        diskCacheHit: diskHit,
        urlWarmed: warmed,
        isHls: isHls,
      );
      if (generation != _activateGeneration) return;
      unawaited(_preloadControllerSlots(index, tier: tier));
      await WakelockPlus.enable();
    } catch (e) {
      debugPrint('Clip activate failed: $e');
      if (generation == _activateGeneration) {
        _activationError = 'Playback failed';
      }
    } finally {
      if (generation == _activateGeneration) {
        _activating = false;
        if (mounted) setState(() {});
      }
    }
  }

  /// Partial byte-range prefetch for adjacent reels (not full player buffers).
  Future<void> _prefetchAdjacent(
    int centerIndex, {
    double velocity = 0,
    ClipsNetworkTier? tier,
  }) async {
    final clips = ref.read(clipsProvider).clips;
    if (clips.isEmpty) return;

    final effectiveTier = tier ?? await _network.refresh();
    if (!_network.shouldPrefetch) return;
    final prefetcher = _prefetcher;
    if (prefetcher == null) return;

    final byteBudget = _network.prefetchByteBudget(effectiveTier);
    if (byteBudget <= 0) return;

    final offsets = velocity >= 2.5 ? const [-2, -1, 1, 2] : const [-1, 1];
    final media = ref.read(mediaServiceProvider);

    for (final offset in offsets) {
      final target = centerIndex + offset;
      if (target < 0 || target >= clips.length) continue;

      final video = clips[target];
      if (video.isYoutube) continue;

      final rawUrl = await ClipsPlayback.resolveUrl(video, media);
      if (rawUrl == null || rawUrl.isEmpty) continue;

      final prefetchUrl = await _network.adaptPlayUrl(
        rawUrl,
        tier: effectiveTier,
      );
      unawaited(
        prefetcher.prefetchPartial(prefetchUrl, byteBudget: byteBudget),
      );
    }
  }

  /// Pre-initialize muted ExoPlayer instances for adjacent indices (proxy URIs).
  Future<void> _preloadControllerSlots(
    int centerIndex, {
    ClipsNetworkTier? tier,
  }) async {
    if (!_network.shouldPrefetch) return;

    final clips = ref.read(clipsProvider).clips;
    if (clips.isEmpty) return;

    final proxy = _proxy;
    if (proxy == null) return;

    final effectiveTier = tier ?? await _network.refresh();
    final media = ref.read(mediaServiceProvider);

    for (final offset in const [-1, 1]) {
      final target = centerIndex + offset;
      if (target < 0 || target >= clips.length) continue;

      final video = clips[target];
      if (video.isYoutube) continue;

      final rawUrl = await ClipsPlayback.resolveUrl(video, media);
      if (rawUrl == null || rawUrl.isEmpty) continue;

      final playUrl = await _network.adaptPlayUrl(rawUrl, tier: effectiveTier);
      final proxyUri = proxy.playUri(playUrl);

      unawaited(
        _reels.preload(
          index: target,
          playUri: proxyUri,
          isHls: ApiEndpoints.isHlsUrl(playUrl),
          ahead: offset > 0,
        ),
      );
    }
  }

  void _onPageChanged(int index) {
    final now = DateTime.now();
    if (_lastPageIndex != null && _lastPageChangeTime != null) {
      final elapsedMs = now.difference(_lastPageChangeTime!).inMilliseconds;
      if (elapsedMs > 0) {
        _scrollVelocity =
            (index - _lastPageIndex!).abs() / elapsedMs * 1000;
      }
    }
    _lastPageIndex = index;
    _lastPageChangeTime = now;

    setState(() => _currentIndex = index);
    ref.read(clipsProvider.notifier).loadMoreIfNeeded(index);
    _activateIndex(index);

    if (index > 0 && index % 5 == 0) {
      AdsService.instance.showInterstitial();
    }
  }

  @override
  Widget build(BuildContext context) {
    final clipsState = ref.watch(clipsProvider);

    ref.listen<ClipsState>(clipsProvider, (previous, next) {
      if ((previous?.isLoading ?? false) &&
          !next.isLoading &&
          next.clips.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final index = _currentIndex.clamp(0, next.clips.length - 1);
          _activateIndex(index);
          unawaited(_prefetchAdjacent(index));
          unawaited(_preloadControllerSlots(index));
        });
      }
    });

    if (clipsState.isLoading && clipsState.clips.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primaryAccent),
        ),
      );
    }

    if (clipsState.error != null && clipsState.clips.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded,
                  color: AppColors.errorRed, size: 48),
              const SizedBox(height: 16),
              const Text('Error loading clips',
                  style: TextStyle(color: Colors.white)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.read(clipsProvider.notifier).refresh(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryAccent,
                ),
                child: const Text('Retry',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    if (clipsState.clips.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('No clips available',
                  style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.read(clipsProvider.notifier).refresh(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryAccent,
                ),
                child: const Text('Refresh',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        physics: clipsState.clips.length > 1
            ? const PageScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        itemCount: clipsState.clips.length,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, index) {
          final video = clipsState.clips[index];
          final isActive = index == _currentIndex;
          return _ClipReelPage(
            video: video,
            isActive: isActive,
            controller: isActive ? _reels.activeController : null,
            isReady: _reels.isReadyAt(index),
            isActivating: isActive && _activating,
            error: isActive
                ? (_activationError ?? _reels.lastError)
                : null,
            onRetry: () => _activateIndex(index, force: true),
            onTogglePlayPause: _reels.togglePlayPause,
          );
        },
      ),
      bottomNavigationBar: const SafeArea(
        child: BannerAdWidget(),
      ),
    );
  }
}

class _ClipReelPage extends StatelessWidget {
  const _ClipReelPage({
    required this.video,
    required this.isActive,
    required this.controller,
    required this.isReady,
    required this.isActivating,
    required this.error,
    required this.onRetry,
    required this.onTogglePlayPause,
  });

  final VideoModel video;
  final bool isActive;
  final VideoPlayerController? controller;
  final bool isReady;
  final bool isActivating;
  final String? error;
  final VoidCallback onRetry;
  final Future<void> Function() onTogglePlayPause;

  @override
  Widget build(BuildContext context) {
    final showVideo =
        isActive && isReady && controller != null && controller!.value.isInitialized;
    // Instagram-style: keep poster visible while buffering in the background.
    final showPoster = isActive && !showVideo && error == null;
    final showBuffering = isActive && isActivating && !showVideo && error == null;

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        if (showPoster) _ClipPoster(video: video),
        if (isActive && video.isYoutube && (video.youtubeVideoId ?? '').isNotEmpty)
          _ClipYoutubeEmbed(videoId: video.youtubeVideoId!)
        else if (showVideo)
          _ReelVideoLayer(
            controller: controller!,
            onTogglePlayPause: onTogglePlayPause,
          )
        else if (isActive && error != null)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryAccent,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        if (showBuffering)
          Positioned(
            left: 0,
            right: 0,
            bottom: 120,
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  color: AppColors.primaryAccent.withValues(alpha: 0.85),
                  strokeWidth: 2.5,
                ),
              ),
            ),
          ),
        _ClipChrome(video: video),
      ],
    );
  }
}

class _ReelVideoLayer extends StatefulWidget {
  const _ReelVideoLayer({
    required this.controller,
    required this.onTogglePlayPause,
  });

  final VideoPlayerController controller;
  final Future<void> Function() onTogglePlayPause;

  @override
  State<_ReelVideoLayer> createState() => _ReelVideoLayerState();
}

class _ReelVideoLayerState extends State<_ReelVideoLayer> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTick);
  }

  @override
  void didUpdateWidget(_ReelVideoLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTick);
      widget.controller.addListener(_onTick);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final w = c.value.size.width;
    final h = c.value.size.height;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTogglePlayPause,
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          alignment: Alignment.center,
          child: SizedBox(
            width: w > 0 ? w : 1080,
            height: h > 0 ? h : 1920,
            child: VideoPlayer(c),
          ),
        ),
      ),
    );
  }
}

class _ClipPoster extends StatelessWidget {
  const _ClipPoster({required this.video});

  final VideoModel video;

  @override
  Widget build(BuildContext context) {
    final thumb = video.thumbnailPath;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumb != null && thumb.isNotEmpty)
          CachedNetworkImage(imageUrl: thumb, fit: BoxFit.cover)
        else
          const ColoredBox(color: Colors.black),
      ],
    );
  }
}

class _ClipChrome extends StatefulWidget {
  const _ClipChrome({required this.video});

  final VideoModel video;

  @override
  State<_ClipChrome> createState() => _ClipChromeState();
}

class _ClipChromeState extends State<_ClipChrome> {
  bool _isLiked = false;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 280,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 40,
          left: 16,
          right: 80,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.video.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (widget.video.description.isNotEmpty)
                Text(
                  widget.video.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
            ],
          ),
        ),
        Positioned(
          bottom: 40,
          right: 16,
          child: Column(
            children: [
              _actionButton(
                icon: _isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_outline_rounded,
                color: _isLiked ? AppColors.accentRed : Colors.white,
                label: 'Like',
                onTap: () => setState(() => _isLiked = !_isLiked),
              ),
              const SizedBox(height: 24),
              _actionButton(
                icon: Icons.chat_bubble_outline_rounded,
                color: Colors.white,
                label: 'Comment',
                onTap: () {},
              ),
              const SizedBox(height: 24),
              _actionButton(
                icon: Icons.share_rounded,
                color: Colors.white,
                label: 'Share',
                onTap: () {
                  SharePlus.instance.share(
                    ShareParams(
                      text:
                          'Check out this clip: ${widget.video.title} on Palm TV!',
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 30),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClipYoutubeEmbed extends StatelessWidget {
  const _ClipYoutubeEmbed({required this.videoId});

  final String videoId;

  String get _embedHtml {
    final id = const HtmlEscape().convert(videoId);
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <style>
    html, body { margin:0; padding:0; background:#000; width:100%; height:100%; overflow:hidden; }
    iframe { position:fixed; inset:0; width:100%; height:100%; border:0; }
  </style>
</head>
<body>
  <iframe
    src="https://www.youtube.com/embed/$id?autoplay=1&mute=1&playsinline=1&rel=0&modestbranding=1&controls=1&loop=1&playlist=$id&enablejsapi=1"
    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; fullscreen"
    allowfullscreen
    referrerpolicy="strict-origin-when-cross-origin"
  ></iframe>
</body>
</html>
''';
  }

  @override
  Widget build(BuildContext context) {
    return InAppWebView(
      initialData: InAppWebViewInitialData(data: _embedHtml),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        iframeAllowFullscreen: true,
        useHybridComposition: true,
        supportZoom: false,
        disableHorizontalScroll: true,
        disableVerticalScroll: true,
        transparentBackground: true,
        allowsBackForwardNavigationGestures: false,
      ),
    );
  }
}
