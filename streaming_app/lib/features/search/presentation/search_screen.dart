import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/watch_progress_provider.dart';
import '../../ads/widgets/banner_ad_widget.dart';
import '../../home/provider/home_feed_provider.dart';
import '../provider/search_provider.dart';
import '../../shared/widgets/channel_tile.dart';
import '../../player/presentation/video_details_screen.dart';
import '../../player/live_playback_router.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(searchProvider);
    final feedAsync = ref.watch(homeFeedProvider);

    return Scaffold(
      backgroundColor: context.primaryBg,
      appBar: AppBar(
        backgroundColor: context.primaryBg,
        elevation: 0,
        titleSpacing: 16,
        title: Container(
          height: 44,
          decoration: BoxDecoration(
            color: context.secondaryBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _focusNode.hasFocus ? AppColors.primaryAccent : Colors.transparent,
              width: 1,
            ),
          ),
          child: TextField(
            controller: _searchController,
            focusNode: _focusNode,
            autofocus: true,
            onChanged: (value) {
              setState(() {
                _searchQuery = value;
              });
              ref.read(searchProvider.notifier).search(value);
            },
            style: TextStyle(color: context.textPrimary, fontSize: 16),
            decoration: InputDecoration(
              hintText: 'Search movies, series, clips...',
              hintStyle: TextStyle(color: context.textSecondary, fontSize: 15),
              prefixIcon: Icon(Icons.search_rounded, color: context.textSecondary),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.cancel_rounded, color: context.textTertiary),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _searchQuery = '';
                        });
                        ref.read(searchProvider.notifier).search('');
                      },
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          if (searchState.isLoading && _searchQuery.isNotEmpty)
            LinearProgressIndicator(color: AppColors.primaryAccent, backgroundColor: Colors.transparent, minHeight: 2),
          const Center(child: BannerAdWidget()),
          Expanded(
            child: _searchQuery.trim().isEmpty
                ? _buildTopSearches(feedAsync)
                : _buildSearchResults(searchState),
          ),
        ],
      ),
    );
  }

  Widget _buildTopSearches(AsyncValue feedAsync) {
    return feedAsync.when(
      data: (feed) {
        // Just take all videos, shuffle slightly to look like "Top Searches"
        final allVideos = [];
        for (final c in feed.categories) {
          allVideos.addAll(c.videos);
        }
        final topSearches = allVideos.take(15).toList();

        if (topSearches.isEmpty) {
          return Center(
            child: Text('Type to start searching...', style: TextStyle(color: context.textSecondary)),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              child: Text(
                'Top Searches',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.symmetric(vertical: 8),
                itemCount: topSearches.length,
                separatorBuilder: (context, index) => SizedBox(height: 2),
                itemBuilder: (context, index) {
                  final video = topSearches[index];
                  return InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => VideoDetailsScreen(video: video),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Container(
                              width: 140,
                              height: 80,
                              color: context.tertiaryBg,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  video.thumbnailPath != null
                                      ? CachedNetworkImage(
                                          imageUrl: video.thumbnailPath!,
                                          fit: BoxFit.cover,
                                          memCacheWidth: (140 *
                                                  MediaQuery.devicePixelRatioOf(
                                                    context,
                                                  ))
                                              .round(),
                                          memCacheHeight: (80 *
                                                  MediaQuery.devicePixelRatioOf(
                                                    context,
                                                  ))
                                              .round(),
                                        )
                                      : Icon(Icons.movie,
                                          color: context.textSecondary),
                                  Builder(
                                    builder: (context) {
                                      ref.watch(watchProgressProvider);
                                      final fraction = ref
                                          .read(watchProgressProvider.notifier)
                                          .progressFractionFor(video.id);
                                      if (fraction <= 0.02 ||
                                          fraction >= 0.95) {
                                        return const SizedBox.shrink();
                                      }
                                      return Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: SizedBox(
                                          height: 3,
                                          child: Stack(
                                            children: [
                                              Container(
                                                color: Colors.white
                                                    .withValues(alpha: 0.28),
                                              ),
                                              FractionallySizedBox(
                                                widthFactor:
                                                    fraction.clamp(0.02, 1.0),
                                                child: Container(
                                                  color: AppColors.accentRed,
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
                          ),
                          SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              video.title,
                              style: TextStyle(
                                color: context.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Icon(Icons.play_circle_outline_rounded, color: context.textPrimary, size: 32),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
      loading: () => Center(child: CircularProgressIndicator(color: AppColors.primaryAccent)),
      error: (error, stack) => SizedBox.shrink(),
    );
  }

  Widget _buildSearchResults(SearchState searchState) {
    if (searchState.isLoading &&
        searchState.results.isEmpty &&
        searchState.liveChannels.isEmpty) {
      return Center(
        child: CircularProgressIndicator(color: AppColors.primaryAccent),
      );
    }

    if (searchState.error != null &&
        searchState.results.isEmpty &&
        searchState.liveChannels.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded, color: AppColors.errorRed, size: 48),
            SizedBox(height: 16),
            Text('Search failed: ${searchState.error}', style: TextStyle(color: context.textSecondary)),
          ],
        ),
      );
    }

    final results = searchState.results;
    final live = searchState.liveChannels;

    if (results.isEmpty && live.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded, size: 64, color: context.textTertiary.withValues(alpha: 0.5)),
            SizedBox(height: 16),
            Text('No results found for "$_searchQuery"', style: TextStyle(color: context.textSecondary, fontSize: 16)),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (live.isNotEmpty) ...[
          Text(
            'Live TV',
            style: TextStyle(
              color: context.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: live.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final channel = live[index];
                return ChannelTile(
                  channelName: channel.name,
                  channelSlug: channel.slug,
                  logoUrl: channel.logoPath,
                  currentProgram: channel.currentProgram,
                  onTap: () => openLiveChannel(context, ref, channel),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
        ],
        if (results.isNotEmpty) ...[
          Text(
            'Titles',
            style: TextStyle(
              color: context.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.7,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: results.length,
            itemBuilder: (context, index) {
              final video = results[index];
              ref.watch(watchProgressProvider);
              final fraction = ref
                  .read(watchProgressProvider.notifier)
                  .progressFractionFor(video.id);
              return GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => VideoDetailsScreen(video: video),
                    ),
                  );
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    color: context.secondaryBg,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (video.thumbnailPath != null)
                          CachedNetworkImage(
                            imageUrl: video.thumbnailPath!,
                            fit: BoxFit.cover,
                            memCacheWidth: (MediaQuery.sizeOf(context).width /
                                    3 *
                                    MediaQuery.devicePixelRatioOf(context))
                                .round()
                                .clamp(80, 600),
                          )
                        else
                          Icon(Icons.movie, color: context.textTertiary),
                        if (fraction > 0.02 && fraction < 0.95)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: SizedBox(
                              height: 3,
                              child: Stack(
                                children: [
                                  Container(
                                    color:
                                        Colors.white.withValues(alpha: 0.28),
                                  ),
                                  FractionallySizedBox(
                                    widthFactor: fraction.clamp(0.02, 1.0),
                                    child: Container(
                                      color: AppColors.accentRed,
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
              );
            },
          ),
        ],
      ],
    );
  }
}
