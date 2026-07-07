import 'lesson_summary.dart';

/// A course section. Returned in list form by `GET /courses/:id/sections`,
/// and with a nested [lessons] list by `GET /courses/:courseId/sections/:id`.
///
/// The backend's exact section shape beyond id/slug/title isn't documented,
/// so the extra fields are parsed defensively.
class SectionModel {
  const SectionModel({
    required this.id,
    required this.slug,
    required this.title,
    this.description,
    this.lessonsCount,
    this.lessons,
  });

  final int id;
  final String slug;
  final String title;
  final String? description;
  final int? lessonsCount;

  /// Populated only on the section-detail endpoint.
  final List<LessonSummary>? lessons;

  factory SectionModel.fromJson(Map<String, dynamic> json) {
    return SectionModel(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      lessonsCount: json['lessonsCount'] as int?,
      lessons: (json['lessons'] as List<dynamic>?)
          ?.map((e) => LessonSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
