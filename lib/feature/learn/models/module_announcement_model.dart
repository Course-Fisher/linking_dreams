/// An announcement on a module — `GET /modules/:id/announcements`.
/// [content] is HTML (render with `stripHtml`).
class ModuleAnnouncementModel {
  const ModuleAnnouncementModel({
    required this.id,
    required this.title,
    required this.content,
    this.url,
    this.publishedAt,
  });

  final int id;
  final String title;
  final String content;
  final String? url;
  final DateTime? publishedAt;

  factory ModuleAnnouncementModel.fromJson(Map<String, dynamic> json) {
    return ModuleAnnouncementModel(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      url: json['url'] as String?,
      publishedAt:
          DateTime.tryParse(json['publishedAt'] as String? ?? '') ??
          DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
