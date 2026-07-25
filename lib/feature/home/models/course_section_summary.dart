import 'course_lesson_summary.dart';

/// A section as nested in the `sections` array of `GET /courses/:id/preview`.
///
/// The preview endpoint now embeds each section's [lessons], so the course
/// detail screen can render the curriculum without a second call. Note it sends
/// no `slug`, so that field falls back to an empty string.
class CourseSectionSummary {
  const CourseSectionSummary({
    required this.id,
    required this.slug,
    required this.title,
    this.description,
    this.order,
    this.isFree = false,
    this.lessons = const [],
  });

  final int id;
  final String slug;
  final String title;
  final String? description;
  final int? order;

  /// Whole section is free to preview.
  final bool isFree;
  final List<CourseLessonSummary> lessons;

  factory CourseSectionSummary.fromJson(Map<String, dynamic> json) {
    return CourseSectionSummary(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      order: json['order'] as int?,
      isFree: json['isFree'] as bool? ?? false,
      lessons:
          (json['lessons'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(CourseLessonSummary.fromJson)
              .toList() ??
          const [],
    );
  }
}
