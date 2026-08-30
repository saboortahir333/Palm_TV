import 'dart:convert';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/constants/app_colors.dart';

/// Dedicated cinema-style UI for in-app YouTube VOD (classic Indian TV, etc.).
///
/// Layout rules for Android WebView:
/// - Never [ClipRRect] the WebView (breaks surface size).
/// - Give the player an explicit [SizedBox] size from screen width.
/// - Keep chrome outside the platform view.
class YoutubeVodScreen extends StatefulWidget {
  final String title;
  final String videoId;
  final String? description;

  const YoutubeVodScreen({
    super.key,
    required this.title,
    required this.videoId,
    this.description,
  });

  @override
  State<YoutubeVodScreen> createState() => _YoutubeVodScreenState();
}

class _YoutubeVodScreenState extends State<YoutubeVodScreen>
    with SingleTickerProviderStateMixin {
  InAppWebViewController? _controller;
  bool _loading = true;
  bool _reloading = false;
  String? _error;
  late final AnimationController _pulse;

  String get _thumbUrl =>
      'https://i.ytimg.com/vi/${widget.videoId}/hqdefault.jpg';

  String get _embedHtml {
    final id = const HtmlEscape().convert(widget.videoId);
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
    id="player"
    src="https://www.youtube.com/embed/$id?autoplay=1&mute=0&playsinline=1&rel=0&modestbranding=1&controls=1&fs=1&enablejsapi=1&origin=https://www.youtube.com"
    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; fullscreen"
    allowfullscreen
    referrerpolicy="strict-origin-when-cross-origin"
  ></iframe>
  <script>
    setTimeout(function() {
      try {
        var f = document.getElementById('player');
        if (f && f.contentWindow) {
          f.contentWindow.postMessage(JSON.stringify({event:'command',func:'playVideo',args:[]}), '*');
          f.contentWindow.postMessage(JSON.stringify({event:'command',func:'unMute',args:[]}), '*');
        }
      } catch (e) {}
    }, 800);
  </script>
</body>
</html>
''';
  }

  InAppWebViewSettings get _settings => InAppWebViewSettings(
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
        userAgent:
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
      );

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0A0A0F),
      systemNavigationBarIconBrightness: Brightness.light,
    ));
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
    WakelockPlus.enable();
  }

  Future<void> _loadEmbed(InAppWebViewController controller) async {
    await controller.loadData(
      data: _embedHtml,
      mimeType: 'text/html',
      encoding: 'utf-8',
      baseUrl: WebUri('https://www.youtube.com/'),
      historyUrl: WebUri('https://www.youtube.com/'),
    );
  }

  Future<void> _reloadInApp() async {
    if (_reloading) return;
    setState(() {
      _reloading = true;
      _loading = true;
      _error = null;
    });
    try {
      final c = _controller;
      if (c != null) await _loadEmbed(c);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not reload. Tap Retry.');
      }
    } finally {
      if (mounted) setState(() => _reloading = false);
    }
  }

  Future<void> _nudgePlay() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.evaluateJavascript(source: '''
        (function(){
          var frames = document.getElementsByTagName('iframe');
          var target = frames.length ? frames[0].contentWindow : window;
          try {
            target.postMessage(JSON.stringify({event:'command',func:'playVideo',args:[]}), '*');
            target.postMessage(JSON.stringify({event:'command',func:'unMute',args:[]}), '*');
          } catch (e) {}
          var v = document.querySelector('video');
          if (v) { v.muted = false; v.play(); }
        })();
      ''');
    } catch (_) {}
  }

  @override
  void dispose() {
    _pulse.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Atmosphere backdrop (poster blur) — behind chrome only.
          Positioned.fill(
            child: _AtmosphereBackdrop(thumbUrl: _thumbUrl),
          ),
          // Soft brand wash
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.primaryAccent.withValues(alpha: 0.18),
                    const Color(0xFF0A0A0F),
                    AppColors.accentRed.withValues(alpha: 0.10),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          if (isLandscape)
            _buildLandscape(context, size, topPad)
          else
            _buildPortrait(context, size),
        ],
      ),
    );
  }

  Widget _buildPortrait(BuildContext context, Size size) {
    final stageWidth = size.width;
    final stageHeight = stageWidth * 9 / 16;

    return SafeArea(
      bottom: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CinemaAppBar(
            title: widget.title,
            onBack: () => Navigator.of(context).maybePop(),
            onRetry: _reloading ? null : _reloadInApp,
            reloading: _reloading,
          ),
          const SizedBox(height: 8),
          // Explicit stage size — avoids broken AspectRatio + Expanded nesting.
          SizedBox(
            width: stageWidth,
            height: stageHeight,
            child: _PlayerStage(
              loading: _loading,
              error: _error,
              pulse: _pulse,
              thumbUrl: _thumbUrl,
              onRetry: _reloadInApp,
              reloading: _reloading,
              webView: _buildWebView(),
            ),
          ),
          Expanded(
            child: _MetaSheet(
              title: widget.title,
              description: widget.description,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscape(BuildContext context, Size size, double topPad) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Full-bleed player in landscape for proper video size.
        Positioned.fill(
          child: _PlayerStage(
            loading: _loading,
            error: _error,
            pulse: _pulse,
            thumbUrl: _thumbUrl,
            onRetry: _reloadInApp,
            reloading: _reloading,
            edgeToEdge: true,
            webView: _buildWebView(),
          ),
        ),
        // Floating glass chrome
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.only(top: topPad),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.75),
                  Colors.transparent,
                ],
              ),
            ),
            child: _CinemaAppBar(
              title: widget.title,
              onBack: () => Navigator.of(context).maybePop(),
              onRetry: _reloading ? null : _reloadInApp,
              reloading: _reloading,
              translucent: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWebView() {
    return InAppWebView(
      initialSettings: _settings,
      onWebViewCreated: (controller) async {
        _controller = controller;
        await _loadEmbed(controller);
      },
      onLoadStart: (controller, url) {
        if (!mounted) return;
        setState(() {
          _loading = true;
          _error = null;
        });
      },
      onLoadStop: (controller, url) async {
        if (!mounted) return;
        setState(() => _loading = false);
        await _nudgePlay();
      },
      onReceivedError: (controller, request, error) {
        if (!mounted) return;
        if (request.isForMainFrame ?? true) {
          setState(() {
            _loading = false;
            _error = 'YouTube failed to load in-app. Tap Retry.';
          });
        }
      },
      shouldOverrideUrlLoading: (controller, action) async {
        final uri = action.request.url;
        if (uri == null) return NavigationActionPolicy.CANCEL;
        final host = uri.host.toLowerCase();
        if (uri.scheme == 'intent' ||
            uri.scheme == 'vnd.youtube' ||
            uri.scheme == 'market') {
          return NavigationActionPolicy.CANCEL;
        }
        if (host.contains('youtube.com') ||
            host.contains('youtube-nocookie.com') ||
            host.contains('youtu.be') ||
            host.contains('googlevideo.com') ||
            host.contains('google.com') ||
            host.contains('gstatic.com') ||
            host.contains('ytimg.com') ||
            host.contains('ggpht.com') ||
            host.isEmpty) {
          return NavigationActionPolicy.ALLOW;
        }
        return NavigationActionPolicy.CANCEL;
      },
      onCreateWindow: (controller, createWindowAction) async => false,
    );
  }
}

// ── Atmosphere ───────────────────────────────────────────────────────────────

class _AtmosphereBackdrop extends StatelessWidget {
  final String thumbUrl;

  const _AtmosphereBackdrop({required this.thumbUrl});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: thumbUrl,
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => const ColoredBox(color: Color(0xFF0A0A0F)),
          placeholder: (_, _) => const ColoredBox(color: Color(0xFF0A0A0F)),
        ),
        BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: ColoredBox(
            color: Colors.black.withValues(alpha: 0.72),
          ),
        ),
      ],
    );
  }
}

// ── Top bar ──────────────────────────────────────────────────────────────────

class _CinemaAppBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final VoidCallback? onRetry;
  final bool reloading;
  final bool translucent;

  const _CinemaAppBar({
    required this.title,
    required this.onBack,
    required this.onRetry,
    required this.reloading,
    this.translucent = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      child: Row(
        children: [
          _GlassIconButton(
            icon: Icons.arrow_back_rounded,
            onTap: onBack,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF0033), Color(0xFFCC0000)],
                        ),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'YT',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'PALM CINEMA',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.45),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 8),
            _GlassIconButton(
              icon: Icons.refresh_rounded,
              onTap: onRetry!,
              spinning: reloading,
            ),
          ],
        ],
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool spinning;

  const _GlassIconButton({
    required this.icon,
    required this.onTap,
    this.spinning = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: spinning ? null : onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: spinning
              ? const Padding(
                  padding: EdgeInsets.all(11),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

// ── Player stage ─────────────────────────────────────────────────────────────

class _PlayerStage extends StatelessWidget {
  final bool loading;
  final String? error;
  final AnimationController pulse;
  final String thumbUrl;
  final VoidCallback onRetry;
  final bool reloading;
  final Widget webView;
  final bool edgeToEdge;

  const _PlayerStage({
    required this.loading,
    required this.error,
    required this.pulse,
    required this.thumbUrl,
    required this.onRetry,
    required this.reloading,
    required this.webView,
    this.edgeToEdge = false,
  });

  @override
  Widget build(BuildContext context) {
    final frame = Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        // Keep WebView always in tree when no hard error — never clip it.
        if (error == null) webView,
        if (loading && error == null)
          FadeTransition(
            opacity: Tween(begin: 0.55, end: 1.0).animate(pulse),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: thumbUrl,
                  fit: BoxFit.cover,
                  color: Colors.black54,
                  colorBlendMode: BlendMode.darken,
                  errorWidget: (_, _, _) =>
                      const ColoredBox(color: Colors.black),
                ),
                const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.accentRed,
                        ),
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Preparing cinema stream…',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (error != null)
          ColoredBox(
            color: const Color(0xFF0A0A0F),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.ondemand_video_rounded,
                      size: 40,
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: reloading ? null : onRetry,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accentRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      icon: reloading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(reloading ? 'Retrying…' : 'Retry playback'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        // Thin top accent line (design only — does not clip WebView).
        if (!edgeToEdge)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 2,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    AppColors.accentRed,
                    AppColors.primaryAccent,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
      ],
    );

    if (edgeToEdge) return frame;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 0),
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentRed.withValues(alpha: 0.12),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: frame,
    );
  }
}

// ── Metadata sheet ───────────────────────────────────────────────────────────

class _MetaSheet extends StatelessWidget {
  final String title;
  final String? description;

  const _MetaSheet({
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final desc = description?.trim();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [AppColors.accentRed, AppColors.primaryAccent],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'NOW PLAYING',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.secondaryAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded,
                          size: 14, color: AppColors.secondaryAccent),
                      SizedBox(width: 5),
                      Text(
                        'Official YT',
                        style: TextStyle(
                          color: AppColors.secondaryAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                height: 1.2,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: const [
                _Chip(label: 'Indian TV', icon: Icons.tv_rounded),
                _Chip(label: 'YouTube', icon: Icons.play_circle_outline_rounded),
                _Chip(label: 'In-app', icon: Icons.phone_android_rounded),
              ],
            ),
            if (desc != null && desc.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                desc,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Stream stays inside Palm TV · Rotate for cinema mode',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;

  const _Chip({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white70),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
