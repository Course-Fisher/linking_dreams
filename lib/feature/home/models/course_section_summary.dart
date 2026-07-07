/// A lightweight section reference as nested in `GET /courses/:id`'s
/// `sections` array (id/slug/title only — no lessons).
class CourseSectionSummary {
  const CourseSectionSummary({
    required this.id,
    required this.slug,
    required this.title,
  });

  final int id;
  final String slug;
  final String title;

  factory CourseSectionSummary.fromJson(Map<String, dynamic> json) {
    return CourseSectionSummary(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
    );
  }
}
