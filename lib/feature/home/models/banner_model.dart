/// A Home-screen promotional banner returned by `GET /banners`.
///
/// The backend's exact banner shape isn't documented yet, so parsing checks a
/// few likely key names for the image/link fields rather than assuming one.
class BannerModel {
  const BannerModel({required this.id, this.title, this.imageUrl, this.link});

  final int id;
  final String? title;
  final String? imageUrl;
  final String? link;

  factory BannerModel.fromJson(Map<String, dynamic> json) {
    return BannerModel(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String?,
      imageUrl:
          json['image'] as String? ??
          json['imageUrl'] as String? ??
          json['thumbnail'] as String?,
      link:
          json['link'] as String? ??
          json['url'] as String? ??
          json['actionUrl'] as String?,
    );
  }
}
