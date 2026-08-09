import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/services/media_service.dart';
import '../../../core/services/live_channel_service.dart';
import '../../../models/banner_model.dart';
import '../../../models/category_model.dart';
import '../../../models/live_channel_model.dart';
import '../../../models/video_model.dart';
import '../presentation/home_feed_state.dart';
import '../../shared/widgets/banner_carousel.dart';

final mediaServiceProvider = Provider<MediaService>((ref) {
  final client = ref.watch(apiClientProvider);
  return MediaService(client);
});

final liveChannelServiceProvider = Provider<LiveChannelService>((ref) {
  final client = ref.watch(apiClientProvider);
  return LiveChannelService(client);
});

final homeFeedProvider = FutureProvider<HomeFeedState>((ref) async {
  final mediaService = ref.watch(mediaServiceProvider);

  try {
    final results = await Future.wait([
      mediaService.getHomeFeedParsed(),
      mediaService.getBanners(),
    ]);
    final data = results[0] as ({
      List<VideoModel> featuredVideos,
      List<CategoryModel> categories,
      List<LiveChannelModel> liveChannels,
    });
    final banners = results[1] as List<BannerModel>;

    final bannerItems = banners
        .map(
          (b) => BannerItem(
            imageUrl:
                b.imageUrl ??
                'https://images.unsplash.com/photo-1616530940355-351fabd9524b?q=80&w=1280&auto=format&fit=crop',
            title: b.title,
          ),
        )
        .toList();

    return HomeFeedState(
      banners: bannerItems,
      featuredVideos: data.featuredVideos,
      categories: data.categories,
      liveChannels: data.liveChannels,
    );
  } catch (e) {
    throw Exception('Failed to pull API streaming configuration payloads: $e');
  }
});
