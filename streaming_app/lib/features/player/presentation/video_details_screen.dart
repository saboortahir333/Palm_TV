import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/ads/ads_service.dart';
import '../../../core/providers/user_data_provider.dart';
import '../../../core/providers/watch_progress_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../models/video_model.dart';
import '../../home/provider/home_feed_provider.dart';
import '../playback_launcher.dart';
import '../../downloads/presentation/download_controls.dart';
import '../../ads/widgets/banner_ad_widget.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

class VideoDetailsScreen extends ConsumerStatefulWidget {
  final VideoModel video;

  const VideoDetailsScreen({super.key, required this.video});

  @override
  ConsumerState<VideoDetailsScreen> createState() => _VideoDetailsScreenState();
}

class _VideoDetailsScreenState extends ConsumerState<VideoDetailsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _selectedSeason = 1;          // int, not String
  late List<int> _availableSeasons; // derived from real episode data
  IconData? _selectedRatingIcon;
  late VideoModel _video;
  bool _hydrating = false;

  // Pure Netflix Colors
  static const Color netflixBlack = Color(0xFF000000);
  static const Color netflixDarkGrey = Color(0xFF141414);
  static const Color netflixGrey = Color(0xFF2B2B2B);
  static const Color netflixRed = Color(0xFFE50914);
  static const Color netflixGreen = Color(0xFF46D369);

  @override
  void initState() {
    super.initState();
    _video = widget.video;
    _syncSeasonsFromVideo();
    _tabController = TabController(
      length: _video.videoType == 'series' ? 3 : 2,
      vsync: this,
    );
    // Discovery payloads are slim (no streams/episodes) — hydrate play metadata.
    if (_video.streams.isEmpty ||
        (_video.videoType == 'series' && _video.episodes.isEmpty)) {
      _hydrateVideoDetails();
    }
  }

  void _syncSeasonsFromVideo() {
    _availableSeasons = _video.episodes
        .map((e) => e.seasonNumber)
        .toSet()
        .toList()
      ..sort();
    if (_availableSeasons.isEmpty) _availableSeasons = [1];
    _selectedSeason = _availableSeasons.first;
  }

  Future<void> _hydrateVideoDetails() async {
    if (_hydrating || _video.id <= 0) return;
    _hydrating = true;
    try {
      final full = await ref.read(mediaServiceProvider).getVideoDetails(_video.id);
      if (!mounted) return;
      setState(() {
        _video = full;
        _syncSeasonsFromVideo();
        final wantLen = _video.videoType == 'series' ? 3 : 2;
        if (_tabController.length != wantLen) {
          _tabController.dispose();
          _tabController = TabController(length: wantLen, vsync: this);
        }
      });
    } catch (_) {
      // Keep slim discovery payload; play may still work via videoUrl.
    } finally {
      _hydrating = false;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSeries = _video.videoType == 'series';
    ref.watch(watchProgressProvider);
    final titleProgress = ref
        .read(watchProgressProvider.notifier)
        .bestForVideo(_video.id);
    final canResumeTitle = titleProgress?.isResumable == true;

    return Scaffold(
      backgroundColor: netflixBlack,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            // ── HERO IMAGE & APP BAR ───────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 450,
            pinned: true,
            backgroundColor: netflixBlack,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              IconButton(icon: const Icon(Icons.cast, color: Colors.white), onPressed: () {}),
              IconButton(icon: const Icon(Icons.search, color: Colors.white), onPressed: () {}),
              Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    width: 32,
                    height: 32,
                    color: Colors.blue, // Mock profile icon
                    child: const Icon(Icons.person, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (_video.thumbnailPath != null)
                    CachedNetworkImage(
                      imageUrl: _video.thumbnailPath!,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      memCacheWidth: (MediaQuery.sizeOf(context).width *
                              MediaQuery.devicePixelRatioOf(context))
                          .round()
                          .clamp(320, 1600),
                      memCacheHeight: (450 *
                              MediaQuery.devicePixelRatioOf(context))
                          .round()
                          .clamp(200, 1200),
                      placeholder: (context, url) => Container(color: netflixDarkGrey),
                      errorWidget: (context, url, error) => Container(color: netflixDarkGrey, child: const Center(child: Icon(Icons.broken_image, color: Colors.white54, size: 50))),
                    )
                  else
                    Container(color: netflixDarkGrey),
                    
                  // Netflix perfect bottom fade to black
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.5, 0.8, 1.0],
                        colors: [
                          Colors.transparent,
                          netflixBlack.withValues(alpha: 0.6),
                          netflixBlack,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── METADATA & BUTTONS ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Palm TV Series / Film badge
                  Row(
                    children: [
                      SvgPicture.asset(
                        'assets/images/logo.svg',
                        height: 24,
                        width: 24,
                        colorFilter: const ColorFilter.mode(
                          AppColors.accentRed,
                          BlendMode.srcIn,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isSeries ? 'S E R I E S' : 'F I L M',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          letterSpacing: 3.0,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  
                  // Title
                  Text(
                    _video.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  
                  // Metadata Row
                  Row(
                    children: [
                      const Text(
                        '98% Match',
                        style: TextStyle(color: netflixGreen, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        '2024',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: const Text(
                          'TV-MA',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (isSeries)
                        Text(
                          '${_availableSeasons.length} Season${_availableSeasons.length != 1 ? 's' : ''}',
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                        )
                      else if (_video.duration != null)
                        Text(
                          _formatSeconds(_video.duration!),
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      if (_video.isIndianContent) ...[
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: const Text(
                            'IN',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white54, width: 1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: const Text(
                          'HD',
                          style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  // Netflix Play Button (White)
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                        elevation: 0,
                      ),
                      onPressed: () {
                        Future<void> openPlayer() async {
                          if (!_video.hasInAppPlayback) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'This title is not ready to stream yet. '
                                  'Licensed episode URLs must be added in admin.',
                                ),
                              ),
                            );
                            return;
                          }
                          if (_video.videoType == 'series' &&
                              _video.episodes.isNotEmpty) {
                            // Netflix behaviour: Play starts Episode 1 of Season 1
                            // unless the user already has mid-series progress.
                            final progressEntry = ref
                                .read(watchProgressProvider.notifier)
                                .bestForVideo(_video.id);
                            final resumeEpisodeId = progressEntry?.episodeId;

                            var targetEpisodes = _video.episodes
                                .where((e) =>
                                    e.seasonNumber == _availableSeasons.first)
                                .toList()
                              ..sort((a, b) =>
                                  a.episodeNumber.compareTo(b.episodeNumber));

                            if (resumeEpisodeId != null) {
                              final match = _video.episodes
                                  .where((e) => e.id == resumeEpisodeId)
                                  .toList();
                              if (match.isNotEmpty) {
                                targetEpisodes = match;
                              }
                            }

                            // Prefer an episode that actually has a stream URL.
                            final playable = targetEpisodes
                                .where((e) =>
                                    e.videoUrl.trim().isNotEmpty ||
                                    VideoModel.extractYoutubeVideoId(
                                            e.videoUrl) !=
                                        null)
                                .toList();
                            final pool =
                                playable.isNotEmpty ? playable : targetEpisodes;

                            if (pool.isNotEmpty) {
                              final ep = pool.first;
                              final yt = VideoModel.extractYoutubeVideoId(
                                  ep.videoUrl);
                              if (ep.videoUrl.trim().isEmpty && yt == null) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'No in-app stream for this episode yet.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              final epVideo = VideoModel(
                                id: ep.id,
                                title:
                                    'S${ep.seasonNumber}:E${ep.episodeNumber} ${ep.title}',
                                description:
                                    ep.description ?? _video.description,
                                thumbnailPath:
                                    ep.thumbnailUrl ?? _video.thumbnailPath,
                                videoType: 'vod',
                                videoUrl: ep.videoUrl,
                                duration: ep.duration,
                                isFeatured: false,
                                isActive: true,
                                contentRegion: _video.contentRegion,
                                contentLanguage: _video.contentLanguage,
                                streams: [],
                              );
                              if (!mounted) return;
                              await launchVideoPlayback(
                                context,
                                ref,
                                video: epVideo,
                                seriesVideoId: _video.id,
                                episodeId: ep.id,
                                showInterstitial: false,
                              );
                              return;
                            }
                          }
                          if (!mounted) return;
                          await launchVideoPlayback(
                            context,
                            ref,
                            video: _video,
                            showInterstitial: false,
                          );
                        }

                        AdsService.instance.showInterstitial(
                          onDone: () {
                            openPlayer();
                          },
                        );
                      },
                      icon: Icon(
                        canResumeTitle
                            ? Icons.play_arrow_rounded
                            : Icons.play_arrow,
                        size: 32,
                      ),
                      label: Text(
                        canResumeTitle ? 'Continue' : 'Play',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (canResumeTitle && titleProgress != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: titleProgress.progressFraction.clamp(0.02, 1.0),
                        minHeight: 3,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          netflixRed,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const Center(child: BannerAdWidget()),
                  const SizedBox(height: 12),
                  
                  // Download button with pause / cancel while in progress
                  VideoDetailsDownloadBar(
                    videoId: _video.id,
                    title: _video.title,
                    description: _video.description,
                    thumbnailUrl: _video.thumbnailPath,
                    duration: _video.duration,
                    // The player's own source, not the pre-collapsed
                    // downloadUrl — quality selection needs the real
                    // rendition ladder, which downloadUrl already discarded.
                    networkUrl: _video.videoUrl,
                    streams: _video.streams,
                    backgroundColor: netflixGrey,
                  ),
                  const SizedBox(height: 16),
                  
                  // Synopsis
                  Text(
                    _video.description.isNotEmpty 
                        ? _video.description 
                        : 'A mind-bending journey begins. Watch instantly in stunning high definition only on Palm TV.',
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  
                  // Mock Cast/Creator Text
                  const Text(
                    'Starring: John Doe, Jane Smith, Alex Johnson',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Creator: Michael Director',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Action Icons Row
                  Consumer(builder: (context, ref, _) {
                    final userData = ref.watch(userDataProvider);
                    final isFavorite = userData.isFavoriteVideo(_video.id);

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        _buildActionIcon(
                          isFavorite ? Icons.check : Icons.add_rounded,
                          'My List',
                          onTap: () async {
                            final result = await ref
                                .read(userDataProvider.notifier)
                                .toggleFavorite(
                                  videoId: _video.id,
                                  videoJson: _videoToJson(_video),
                                );

                            if (!context.mounted) return;
                            if (result == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Failed to update My List'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  result
                                      ? 'Added to My List'
                                      : 'Removed from My List',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 48),
                        _buildActionIcon(
                          _selectedRatingIcon ?? Icons.thumb_up_alt_outlined,
                          'Rate',
                          onTap: () {
                            _showRateBottomSheet(context);
                          },
                        ),
                        const SizedBox(width: 48),
                        _buildActionIcon(
                          Icons.share_rounded,
                          'Share',
                          onTap: () {
                            Share.share('Check out ${_video.title} on Palm TV! https://palmtv.com/video/${_video.id}');
                          },
                        ),
                      ],
                    );
                  }),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          
          // ── TAB BAR ────────────────────────────────────────────────────────
          SliverPersistentHeader(
            pinned: true,
            delegate: _SliverAppBarDelegate(
              Container(
                color: netflixBlack,
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  indicatorColor: netflixRed,
                  indicatorWeight: 4,
                  indicatorPadding: const EdgeInsets.only(top: 44), // Push indicator to top like Netflix
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white54,
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  dividerColor: Colors.transparent, // Remove line under tabs
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    if (isSeries) const Tab(text: 'Episodes'),
                    const Tab(text: 'Collection'),
                    const Tab(text: 'More Like This'),
                  ],
                ),
              ),
            ),
          ),
          ];
        },
        // ── TAB CONTENT ────────────────────────────────────────────────────
        body: TabBarView(
          controller: _tabController,
          children: [
            if (isSeries) _buildEpisodesTab(),
            _buildMockTab('Collection items will appear here.'),
            _buildMockTab('More similar content will appear here.'),
          ],
        ),
      ),
    );
  }

  Widget _buildEpisodesTab() {
    final episodes = _video.episodes;

    return Container(
      color: netflixBlack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Season Dropdown — built dynamically from real episode data
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: netflixGrey,
                borderRadius: BorderRadius.circular(4),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedSeason,
                  dropdownColor: netflixGrey,
                  icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                  onChanged: (int? newValue) {
                    if (newValue != null) setState(() => _selectedSeason = newValue);
                  },
                  items: _availableSeasons.map<DropdownMenuItem<int>>((int s) {
                    return DropdownMenuItem<int>(
                      value: s,
                      child: Text('Season $s'),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
          
          // Episodes List — filtered by selected season
          Expanded(
            child: episodes.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No episodes yet. Add licensed in-app stream URLs in admin.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54),
                      ),
                    ),
                  )
                : Builder(builder: (context) {
                    final filtered = episodes
                        .where((e) => e.seasonNumber == _selectedSeason)
                        .toList()
                      ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));
                    if (filtered.isEmpty) {
                      return const Center(child: Text('No episodes for this season', style: TextStyle(color: Colors.white54)));
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 32),
                      itemCount: filtered.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final episode = filtered[index];
                        return InkWell(
                          onTap: () {
                            Future<void> openEpisode() async {
                              final yt = VideoModel.extractYoutubeVideoId(
                                  episode.videoUrl);
                              if (episode.videoUrl.trim().isEmpty &&
                                  yt == null) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'No in-app stream for this episode yet.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              final epVideo = VideoModel(
                                id: episode.id,
                                title:
                                    'S${episode.seasonNumber}:E${episode.episodeNumber} ${episode.title}',
                                description:
                                    episode.description ?? _video.description,
                                thumbnailPath: episode.thumbnailUrl ??
                                    _video.thumbnailPath,
                                videoType: 'vod',
                                videoUrl: episode.videoUrl,
                                duration: episode.duration,
                                isFeatured: false,
                                isActive: true,
                                contentRegion: _video.contentRegion,
                                contentLanguage: _video.contentLanguage,
                                streams: [],
                              );
                              if (!mounted) return;
                              await launchVideoPlayback(
                                context,
                                ref,
                                video: epVideo,
                                seriesVideoId: _video.id,
                                episodeId: episode.id,
                              );
                            }

                            openEpisode();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16.0),
                            child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  // Netflix 16:9 Thumbnail
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        if (episode.thumbnailUrl != null)
                                          CachedNetworkImage(
                                            imageUrl: episode.thumbnailUrl!,
                                            width: 140,
                                            height: 79, // 16:9 approx
                                            fit: BoxFit.cover,
                                            placeholder: (context, url) => Container(width: 140, height: 79, color: netflixGrey),
                                            errorWidget: (context, url, error) => Container(width: 140, height: 79, color: netflixGrey, child: const Icon(Icons.image_not_supported, color: Colors.white54)),
                                          )
                                        else if (_video.thumbnailPath != null)
                                          CachedNetworkImage(
                                            imageUrl: _video.thumbnailPath!,
                                            width: 140,
                                            height: 79,
                                            fit: BoxFit.cover,
                                            placeholder: (context, url) => Container(width: 140, height: 79, color: netflixGrey),
                                            errorWidget: (context, url, error) => Container(width: 140, height: 79, color: netflixGrey, child: const Icon(Icons.image_not_supported, color: Colors.white54)),
                                          )
                                        else
                                          Container(
                                            width: 140,
                                            height: 79,
                                            color: netflixGrey,
                                          ),
                                          
                                        // Dark Overlay
                                        Container(
                                          width: 140,
                                          height: 79,
                                          color: Colors.black38,
                                        ),
                                        
                                        // Play Button inside thumb
                                        Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Colors.black.withValues(alpha: 0.5),
                                            border: Border.all(color: Colors.white, width: 1.5),
                                          ),
                                          child: const Icon(Icons.play_arrow, color: Colors.white, size: 24),
                                        ),

                                        // Continue-watching progress
                                        Builder(
                                          builder: (context) {
                                            final epProgress = ref
                                                .read(watchProgressProvider.notifier)
                                                .entryFor(
                                                  _video.id,
                                                  episodeId: episode.id,
                                                );
                                            final fraction =
                                                epProgress?.progressFraction ?? 0;
                                            if (fraction <= 0.02 ||
                                                fraction >= 0.95) {
                                              return const SizedBox.shrink();
                                            }
                                            return Positioned(
                                              left: 0,
                                              right: 0,
                                              bottom: 0,
                                              child: SizedBox(
                                                width: 140,
                                                height: 3,
                                                child: Stack(
                                                  children: [
                                                    Container(
                                                      color: Colors.white
                                                          .withValues(alpha: 0.28),
                                                    ),
                                                    FractionallySizedBox(
                                                      widthFactor: fraction
                                                          .clamp(0.02, 1.0),
                                                      child: Container(
                                                        color: netflixRed,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  
                                  // Title & Duration
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                          Text(
                                            '${episode.episodeNumber}. ${episode.title}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          // Real duration from episode model
                                          Text(
                                            episode.duration != null
                                                ? '${episode.duration! ~/ 60}m'
                                                : '—',
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  
                                  // Download with pause / cancel while in progress
                                  EpisodeDownloadButton(
                                    episodeId: episode.id,
                                    title:
                                        'S${episode.seasonNumber}:E${episode.episodeNumber} ${episode.title}',
                                    description: episode.description ??
                                        _video.description,
                                    thumbnailUrl: episode.thumbnailUrl ??
                                        _video.thumbnailPath,
                                    duration: episode.duration,
                                    // Same reasoning as the movie bar above.
                                    networkUrl: episode.videoUrl,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              
                              // Episode Description spans full width below
                              Text(
                                episode.description != null && episode.description!.isNotEmpty 
                                  ? episode.description! 
                                  : 'Follow the dramatic events in this pivotal episode that changes everything.',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                  }),
          ),
        ],
      ),
    );
  }

  Widget _buildMockTab(String text) {
    return Container(
      color: netflixBlack,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.video_library_rounded, size: 64, color: Colors.white24),
              const SizedBox(height: 16),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionIcon(IconData icon, String label, {VoidCallback? onTap}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 26),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }

  /// DB stores duration in seconds.
  String _formatSeconds(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }

  void _showRateBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: netflixGrey,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 16.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'How do you like this?',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildRateOption(context, setModalState, Icons.thumb_down_alt_outlined, 'Not for me'),
                      _buildRateOption(context, setModalState, Icons.thumb_up_alt_outlined, 'I like this'),
                      _buildRateOption(context, setModalState, Icons.favorite_border_rounded, 'Love this!'),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRateOption(BuildContext context, StateSetter setModalState, IconData icon, String label) {
    final isSelected = _selectedRatingIcon == icon;
    final isLove = icon == Icons.favorite_border_rounded;
    return GestureDetector(
      onTap: () async {
        setModalState(() {
          _selectedRatingIcon = icon;
        });
        setState(() {
          _selectedRatingIcon = icon;
        });
        Navigator.pop(context);

        // Heart ("Love this!") also adds to My List / Profile favorites.
        if (isLove) {
          await ref.read(userDataProvider.notifier).ensureFavorite(
                videoId: _video.id,
                videoJson: _videoToJson(_video),
              );
        }

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isLove
                  ? 'Loved! Added to My List'
                  : 'Thanks for your rating!',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? Colors.white24 : Colors.transparent,
              border: Border.all(color: isSelected ? Colors.white : Colors.white54, width: 2),
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(color: isSelected ? Colors.white : Colors.white70, fontSize: 12, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _videoToJson(VideoModel v) {
    return {
      'id': v.id,
      'category_id': v.categoryId,
      'title': v.title,
      'description': v.description,
      'thumbnail_path': v.thumbnailPath,
      'video_type': v.videoType,
      'video_url': v.videoUrl,
      'duration': v.duration,
      'is_featured': v.isFeatured,
      'is_active': v.isActive,
      'content_region': v.contentRegion,
      'content_language': v.contentLanguage,
      'streams': const [],
    };
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverAppBarDelegate(this.child);

  final Widget child;

  @override
  double get minExtent => 48.0;
  @override
  double get maxExtent => 48.0;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return child;
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) {
    return true;
  }
}
