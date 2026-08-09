import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/user_data_provider.dart';
import '../../../models/live_channel_model.dart';

/// Dedicated in-app YouTube Live player (NOT HLS [VideoPlayerScreen]).
///
/// Plays official youtube.com/embed inside [InAppWebView] — stays in Palm TV.
/// Does NOT open the YouTube app. Uses flutter_inappwebview because
/// webview_flutter crashes on Android YouTube Live resource-error callbacks.
class YoutubeLiveScreen extends ConsumerStatefulWidget {
  final LiveChannelModel channel;
  final String videoId;

  const YoutubeLiveScreen({
    super.key,
    required this.channel,
    required this.videoId,
  });

  @override
  ConsumerState<YoutubeLiveScreen> createState() => _YoutubeLiveScreenState();
}

class _YoutubeLiveScreenState extends ConsumerState<YoutubeLiveScreen> {
  InAppWebViewController? _controller;
  bool _loading = true;
  bool _reloading = false;
  String? _error;

  /// Official embed with Referer — required to avoid YouTube error 153.
  URLRequest get _embedRequest {
    final uri = WebUri(
      'https://www.youtube.com/embed/${widget.videoId}'
      '?autoplay=1&mute=0&playsinline=1&rel=0&modestbranding=1&controls=1&fs=1',
    );
    return URLRequest(
      url: uri,
      headers: const {
        'Referer': 'https://www.youtube.com/',
      },
    );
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
        // Desktop UA avoids some Android WebView "unavailable" Live blocks.
        userAgent:
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
      );

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
    WakelockPlus.enable();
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
      if (c != null) {
        await c.loadUrl(urlRequest: _embedRequest);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not reload YouTube Live. Tap Retry.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _reloading = false);
      }
    }
  }

  Future<void> _nudgePlay() async {
    final c = _controller;
    if (c == null) return;
    // Best-effort: ask the embed iframe to play (official postMessage API).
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

  Future<void> _toggleFavorite() async {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to save live channels to My List.')),
      );
      return;
    }
    await ref.read(userDataProvider.notifier).toggleLiveFavorite(
          liveChannelId: widget.channel.id,
          channelJson: widget.channel.toListingJson(),
        );
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isFav =
        ref.watch(userDataProvider).isFavoriteLiveChannel(widget.channel.id);
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0F14),
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: widget.channel.name,
              subtitle: widget.channel.category.isNotEmpty
                  ? '${widget.channel.category} · YouTube Live'
                  : 'YouTube Live',
              isFavorite: isFav,
              onBack: () => Navigator.of(context).maybePop(),
              onFavorite: _toggleFavorite,
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isLandscape ? 24 : 12,
                  vertical: isLandscape ? 8 : 12,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        // No ClipRRect around the platform WebView — clipping
                        // often forces a 1×1 surface on Android.
                        child: _buildPlayer(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _BottomPanel(
              description: widget.channel.description,
              reloading: _reloading,
              onRetry: _reloadInApp,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    if (_error != null) {
      return ColoredBox(
        color: const Color(0xFF0B0F14),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _reloading ? null : _reloadInApp,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE11D48),
                  ),
                  child: Text(_reloading ? 'Retrying…' : 'Retry in app'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        InAppWebView(
          initialUrlRequest: _embedRequest,
          initialSettings: _settings,
          onWebViewCreated: (controller) {
            _controller = controller;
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
                _error =
                    'YouTube Live failed to load in-app. Tap Retry to try again.';
              });
            }
          },
          shouldOverrideUrlLoading: (controller, action) async {
            final uri = action.request.url;
            if (uri == null) return NavigationActionPolicy.CANCEL;
            final host = uri.host.toLowerCase();
            // Keep navigation inside YouTube / Google media — never jump out
            // to the YouTube native app via intent:// links.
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
          onCreateWindow: (controller, createWindowAction) async {
            // Block pop-ups / external windows.
            return false;
          },
        ),
        if (_loading)
          const ColoredBox(
            color: Colors.black,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Loading YouTube Live in app…',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isFavorite;
  final VoidCallback onBack;
  final VoidCallback onFavorite;

  const _TopBar({
    required this.title,
    required this.subtitle,
    required this.isFavorite,
    required this.onBack,
    required this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFE11D48),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 7, color: Colors.white),
                SizedBox(width: 5),
                Text(
                  'YT LIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: isFavorite ? 'Remove from My List' : 'Add to My List',
            onPressed: onFavorite,
            icon: Icon(
              isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: isFavorite ? AppColors.errorRed : Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomPanel extends StatelessWidget {
  final String? description;
  final bool reloading;
  final VoidCallback onRetry;

  const _BottomPanel({
    required this.description,
    required this.reloading,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF121821),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (description != null && description!.trim().isNotEmpty) ...[
            Text(
              description!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: reloading ? null : onRetry,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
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
                : const Icon(Icons.play_arrow_rounded, size: 20),
            label: Text(reloading ? 'Starting…' : 'Play Live'),
          ),
        ],
      ),
    );
  }
}
