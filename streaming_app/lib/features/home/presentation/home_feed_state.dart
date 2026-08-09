import '../../../models/video_model.dart';
import '../../../models/category_model.dart';
import '../../../models/live_channel_model.dart';
import '../../shared/widgets/banner_carousel.dart';

class HomeFeedState {
  final List<BannerItem> banners;
  final List<VideoModel> featuredVideos;
  final List<CategoryModel> categories;
  final List<LiveChannelModel> liveChannels;

  HomeFeedState({
    required this.banners,
    required this.featuredVideos,
    required this.categories,
    this.liveChannels = const [],
  });
}
