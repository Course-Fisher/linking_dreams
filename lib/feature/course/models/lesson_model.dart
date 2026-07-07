/// Full lesson detail from `GET /sections/:sectionId/lessons/:id`.
///
/// Access-gated: `videoUrl` / `content` are only populated for enrolled
/// students or free-preview lessons — null here means locked, not missing.
class LessonModel {
  const LessonModel({
    required this.id,
    required this.slug,
    required this.title,
    required this.isFreePreview,
    this.videoUrl,
    this.content,
  });

  final int id;
  final String slug;
  final String title;
  final bool isFreePreview;
  final String? videoUrl;
  final String? content;

  bool get isLocked => !isFreePreview && videoUrl == null && content == null;

  factory LessonModel.fromJson(Map<String, dynamic> json) {
    return LessonModel(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      isFreePreview: json['isFreePreview'] as bool? ?? false,
      videoUrl: json['videoUrl'] as String?,
      content: json['content'] as String?,
    );
  }
}
