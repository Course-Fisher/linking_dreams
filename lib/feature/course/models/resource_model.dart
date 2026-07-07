/// A downloadable course resource from `GET /courses/:id/resources`.
///
/// Unpurchased paid resources (`isFree: false` without full access) return a
/// 403 from the detail/download call rather than omitting `fileUrl` here.
class ResourceModel {
  const ResourceModel({
    required this.id,
    required this.title,
    this.fileUrl,
    this.isFree = false,
  });

  final int id;
  final String title;
  final String? fileUrl;
  final bool isFree;

  factory ResourceModel.fromJson(Map<String, dynamic> json) {
    return ResourceModel(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      fileUrl: json['fileUrl'] as String? ?? json['url'] as String?,
      isFree: json['isFree'] as bool? ?? false,
    );
  }
}
