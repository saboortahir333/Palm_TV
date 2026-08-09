import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../ads/widgets/banner_ad_widget.dart';
import '../../home/provider/home_feed_provider.dart';
import '../../shared/widgets/video_card.dart';
import '../../player/presentation/video_details_screen.dart';

class MoviesScreen extends ConsumerWidget {
  const MoviesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedAsync = ref.watch(homeFeedProvider);

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.navClips)),
      body: Column(
        children: [
          const Center(child: BannerAdWidget()),
          Expanded(
            child: feedAsync.when(
              data: (feed) {
                final allVideos =
                    feed.categories.expand((c) => c.videos).toList();

                if (allVideos.isEmpty) {
                  return Center(
                    child: Text(
                      'No clips available',
                      style: TextStyle(color: context.textSecondary),
                    ),
                  );
                }

                return GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.58,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  itemCount: allVideos.length,
                  itemBuilder: (context, index) {
                    final video = allVideos[index];
                    return VideoCard(
                      title: video.title,
                      thumbnailUrl: video.thumbnailPath,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) =>
                                VideoDetailsScreen(video: video),
                          ),
                        );
                      },
                    );
                  },
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(
                  color: AppColors.primaryAccent,
                ),
              ),
              error: (error, stack) => Center(
                child: Text(
                  'Error loading clips: $error',
                  style: const TextStyle(color: AppColors.errorRed),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
