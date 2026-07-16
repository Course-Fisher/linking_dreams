import 'course_model.dart';

/// A course instructor with the profile data the course-detail "Instructors"
/// and instructor-profile screens need.
///
/// This is a superset of [TeacherModel] (which only carries id + name and stays
/// embedded in list/card responses). The backend's exact shape isn't finalised,
/// so every field beyond id/name is nullable and parsed defensively from a few
/// likely key names — sections that lack data are hidden in the UI rather than
/// showing blanks.
class InstructorModel {
  const InstructorModel({
    required this.id,
    required this.name,
    this.headline,
    this.avatarUrl,
    this.bio,
    this.rating,
    this.reviewsCount,
    this.studentsCount,
    this.coursesCount,
    this.courses,
  });

  final String id;
  final String name;

  /// Short tagline under the name, e.g. "I build devs, not just apps.".
  final String? headline;
  final String? avatarUrl;
  final String? bio;

  /// Instructor-level rating / review / student / course totals shown as stats.
  final double? rating;
  final int? reviewsCount;
  final int? studentsCount;
  final int? coursesCount;

  /// The instructor's own courses ("My courses (N)" on the profile screen),
  /// when the backend embeds them (e.g. `GET /instructors/:id`).
  final List<CourseModel>? courses;

  /// Uppercase initials for the avatar fallback (e.g. "Hitesh Choudhary" → "HC").
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  /// True when there's enough data to make a profile screen worth opening
  /// (more than just a bare id + name).
  bool get hasProfile =>
      (headline?.trim().isNotEmpty ?? false) ||
      (bio?.trim().isNotEmpty ?? false) ||
      rating != null ||
      reviewsCount != null ||
      studentsCount != null ||
      coursesCount != null ||
      (courses?.isNotEmpty ?? false);

  factory InstructorModel.fromJson(Map<String, dynamic> json) {
    // `courses` may arrive either as a count (int) or an embedded list.
    final coursesRaw = json['courses'] ?? json['myCourses'];
    final coursesList = coursesRaw is List
        ? coursesRaw
              .whereType<Map<String, dynamic>>()
              .map(CourseModel.fromJson)
              .toList()
        : null;
    return InstructorModel(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      headline:
          json['headline'] as String? ??
          json['title'] as String? ??
          json['tagline'] as String?,
      avatarUrl:
          json['image'] as String? ??
          json['avatarUrl'] as String? ??
          json['avatar'] as String?,
      bio: json['bio'] as String? ?? json['about'] as String?,
      rating:
          (json['rating'] as num?)?.toDouble() ??
          (json['avgRating'] as num?)?.toDouble(),
      reviewsCount: json['reviewsCount'] as int? ?? json['reviews'] as int?,
      studentsCount:
          json['studentsCount'] as int? ??
          json['students'] as int? ??
          json['totalStudents'] as int?,
      coursesCount:
          json['coursesCount'] as int? ??
          (coursesRaw is int ? coursesRaw : coursesList?.length),
      courses: coursesList,
    );
  }
}
