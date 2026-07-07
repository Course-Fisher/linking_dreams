/// A lightweight lesson reference returned by `GET /sections/:sectionId/lessons`
/// and nested inside [SectionModel.lessons] on the section-detail endpoint.
class LessonSummary {
  const LessonSummary({
    required this.id,
    required this.slug,
    required this.title,
    this.isFreePreview = false,
  });

  final int id;
  final String slug;
  final String title;
  final bool isFreePreview;

  factory LessonSummary.fromJson(Map<String, dynamic> json) {
    return LessonSummary(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      isFreePreview: json['isFreePreview'] as bool? ?? false,
    );
  }
}
