import '../core/constants/api_endpoints.dart';

class BannerModel {
  final int id;
  final String title;
  final String? imageUrl;
  final bool active;

  BannerModel({
    required this.id,
    required this.title,
    this.imageUrl,
    required this.active,
  });

  factory BannerModel.fromJson(Map<String, dynamic> json) {
    return BannerModel(
      id: json['id'] != null ? int.tryParse(json['id'].toString()) ?? 0 : 0,
      title: json['title'] ?? '',
      // Backend field is 'image_path' stored as relative path
      imageUrl: ApiEndpoints.buildImageUrl(
        json['image_path'] ?? json['image'] ?? json['url'],
      ),
      active: (json['active'] == 1 || json['active'] == true),
    );
  }
}
