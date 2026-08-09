import 'video_model.dart';

class CategoryModel {
  final int id;
  final String name;
  final String type;
  final List<VideoModel> videos;

  CategoryModel({
    required this.id,
    required this.name,
    required this.type,
    required this.videos,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    var videoList = json['videos'] as List? ?? [];
    List<VideoModel> parsedVideos =
        videoList.map((v) => VideoModel.fromJson(v)).toList();

    return CategoryModel(
      id: json['id'] != null ? int.tryParse(json['id'].toString()) ?? 0 : 0,
      name: json['name'] ?? '',
      type: json['type'] ?? 'movie',
      videos: parsedVideos,
    );
  }
}