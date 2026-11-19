/// The instructor teaching a [CourseModel], as embedded in course responses.
///
/// The course-preview endpoint sends a richer object than the list endpoints:
/// `image`, `bio` and a nested `stats` block. All of it is optional so the
/// lightweight list shape (`{id, name, image}`) still parses.
class TeacherModel {
  const TeacherModel({
    required this.id,
    required this.name,
    this.image,
    this.bio,
    this.coursesCount,
    this.studentsCount,
    this.avgRating,
  });

  final String id;
  final String name;
  final String? image;
  final String? bio;

  /// Flattened from the preview payload's nested `stats` object.
  final int? coursesCount;
  final int? studentsCount;
  final double? avgRating;

  factory TeacherModel.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] is Map<String, dynamic>
        ? json['stats'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return TeacherModel(
      id: json['id']?.toString() ?? '',
      name: (json['name'] as String? ?? '').trim(),
      image: json['image'] as String?,
      bio: json['bio'] as String?,
      coursesCount: stats['coursesCount'] as int?,
      studentsCount: stats['studentsCount'] as int?,
      avgRating: (stats['avgRating'] as num?)?.toDouble(),
    );
  }
}
