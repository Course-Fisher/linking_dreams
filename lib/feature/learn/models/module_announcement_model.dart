import 'file_ref.dart';

/// An announcement on a module — `GET /modules/:id/announcements`.
/// [content] is HTML (render with `stripHtml`).
class ModuleAnnouncementModel {
  const ModuleAnnouncementModel({
    required this.id,
    required this.title,
    required this.content,
    this.url,
    this.files = const [],
    this.publishedAt,
  });

  final int id;
  final String title;
  final String content;
  final String? url;

  /// The teacher's attachments. Images are shown inline, the rest listed as
  /// downloads — see [images] / [downloads].
  final List<FileRef> files;
  final DateTime? publishedAt;

  List<FileRef> get images =>
      files.where((f) => f.isImage && f.url.isNotEmpty).toList();

  List<FileRef> get downloads =>
      files.where((f) => !f.isImage && f.url.isNotEmpty).toList();

  factory ModuleAnnouncementModel.fromJson(Map<String, dynamic> json) {
    return ModuleAnnouncementModel(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      url: json['url'] as String?,
      files: FileRef.listFromJson(json['files']),
      publishedAt:
          DateTime.tryParse(json['publishedAt'] as String? ?? '') ??
          DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
