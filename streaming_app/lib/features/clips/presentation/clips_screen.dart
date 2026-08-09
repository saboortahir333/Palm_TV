import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/ads/ads_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/video_quality_preference.dart';
import '../../../core/providers/video_quality_provider.dart';
import '../../../core/services/hls_quality_resolver.dart';
import '../../../models/video_model.dart';
import '../../ads/widgets/banner_ad_widget.dart';
import '../provider/clips_provider.dart';
import '../../navigation/provider/nav_provider.dart';

class ClipsScreen extends ConsumerStatefulWidget {
  const ClipsScreen({super.key});

  @override
  ConsumerState<ClipsScreen> createState() => _ClipsScreenState();
}

class _ClipsScreenState extends ConsumerState<ClipsScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clipsState = ref.watch(clipsProvider);
    final navIndex = ref.watch(navIndexProvider);
    // Home=0, Clips=1, Search=2, Downloads=3, Profile=4
    final bool isScreenActive = navIndex == 1;

    if (clipsState.isLoading) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: AppColors.primaryAccent)),
      );
    }

    if (clipsState.error != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded, color: AppColors.errorRed, size: 48),
              SizedBox(height: 16),
              Text('Error loading clips', style: TextStyle(color: Colors.white)),
              SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.read(clipsProvider.notifier).refresh(),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryAccent),
                child: Text('Retry', style: TextStyle(color: Colors.white)),
              )
            ],
          ),
        ),
      );
    }

    if (clipsState.clips.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('No clips available', style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    // While Clips is off-screen (IndexedStack still mounts this page), do NOT
    // create media_kit Players. Hot restart disposes native mpv callbacks and
    // will crash the Android process if any Player is alive.
    if (!isScreenActive) {
      final preview = clipsState.clips[_currentIndex.clamp(0, clipsState.clips.length - 1)];
      return Scaffold(
        backgroundColor: Colors.black,
        body: _ClipPoster(video: preview),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        itemCount: clipsState.clips.length,
        onPageChanged: (index) {
          setState(() => _currentIndex = index);
          // Natural break every 5th clip (respects server interval/probability).
          if (index > 0 && index % 5 == 0) {
            AdsService.instance.showInterstitial();
          }
        },
        itemBuilder: (context, index) {
          final video = clipsState.clips[index];
          final isActivePage = index == _currentIndex;

          // Only the current page gets a live native player; neighbors show poster.
          if (!isActivePage) {
            return _ClipPoster(video: video);
          }

          return _ClipPlayerWidget(
            key: ValueKey(
              'clip-player-${video.id}-$index-${ref.watch(videoQualityProvider).name}',
            ),
            video: video,
            isPlaying: true,
            quality: ref.watch(videoQualityProvider),
          );
        },
      ),
      bottomNavigationBar: const SafeArea(
        child: BannerAdWidget(),
      ),
    );
  }
}

class _ClipPoster extends StatelessWidget {
  final VideoModel video;

  const _ClipPoster({required this.video});

  @override
  Widget build(BuildContext context) {
    final thumb = video.thumbnailPath;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumb != null && thumb.isNotEmpty)
          CachedNetworkImage(imageUrl: thumb, fit: BoxFit.cover)
        else
          ColoredBox(color: Colors.black),
        Center(
          child: Icon(Icons.play_circle_outline, color: Colors.white54, size: 64),
        ),
      ],
    );
  }
}

class _ClipPlayerWidget extends StatefulWidget {
  final VideoModel video;
  final bool isPlaying;
  final VideoQualityPreference quality;

  const _ClipPlayerWidget({
    super.key,
    required this.video,
    required this.isPlaying,
    required this.quality,
  });

  @override
  State<_ClipPlayerWidget> createState() => _ClipPlayerWidgetState();
}

class _ClipPlayerWidgetState extends State<_ClipPlayerWidget> {
  late final Player _player;
  late final VideoController _videoController;
  bool _isLiked = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: PlayerConfiguration(bufferSize: 24 * 1024 * 1024),
    );
    _videoController = VideoController(_player);
    _openWithQuality();
  }

  Future<void> _openWithQuality() async {
    String playUrl = widget.video.videoUrl;
    playUrl = await HlsQualityResolver().resolve(
      playUrl: playUrl,
      preference: widget.quality,
      streams: widget.video.streams,
    );
    if (_disposed || playUrl.isEmpty) return;
    await _player.open(Media(playUrl), play: widget.isPlaying);
    if (_disposed) return;
    await _player.setPlaylistMode(PlaylistMode.loop);
  }

  @override
  void didUpdateWidget(_ClipPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_disposed) return;
    if (oldWidget.isPlaying != widget.isPlaying) {
      if (widget.isPlaying) {
        _player.play();
      } else {
        _player.pause();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    // media_kit can SIGABRT on hot restart while disposing; catch Dart-side errors.
    try {
      _player.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: () {
            if (_disposed) return;
            _player.state.playing ? _player.pause() : _player.play();
          },
          child: Video(
            controller: _videoController,
            controls: NoVideoControls,
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 300,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black.withValues(alpha: 0.85)],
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
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8),
              if (widget.video.description.isNotEmpty)
                Text(
                  widget.video.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          bottom: 40,
          right: 16,
          child: Column(
            children: [
              _buildActionButton(
                icon: _isLiked ? Icons.favorite_rounded : Icons.favorite_outline_rounded,
                color: _isLiked ? AppColors.accentRed : Colors.white,
                label: 'Like',
                onTap: () => setState(() => _isLiked = !_isLiked),
              ),
              SizedBox(height: 24),
              _buildActionButton(
                icon: Icons.chat_bubble_outline_rounded,
                color: Colors.white,
                label: 'Comment',
                onTap: () {},
              ),
              SizedBox(height: 24),
              _buildActionButton(
                icon: Icons.share_rounded,
                color: Colors.white,
                label: 'Share',
                onTap: () {
                  Share.share('Check out this clip: ${widget.video.title} on Palm TV!');
                },
              ),
              SizedBox(height: 24),
              _buildActionButton(
                icon: Icons.more_horiz_rounded,
                color: Colors.white,
                label: 'More',
                onTap: () {},
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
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
            padding: EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 30),
          ),
          SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
