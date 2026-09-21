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

  /// This profile with [other]'s fields laid over it — the base for merging a
  /// `GET /instructors/:id` response onto the partial model a course page
  /// already had.
  ///
  /// That response carries headline, bio, stats and courses, and provably no
  /// `id`, `name` or `image`. So the merge is deliberately asymmetric:
  ///
  ///  * **identity** — id, name, photo — stays with `this`, the seed, and is
  ///    only taken from [other] where the seed has nothing. Replacing the
  ///    model wholesale blanked the instructor's photo and name the instant
  ///    the fetch landed, on a screen reached from a card that had both;
  ///  * **everything else** is the endpoint's to answer, so [other] wins when
  ///    it says anything at all.
  InstructorModel mergedWith(InstructorModel other) {
    String keep(String mine, String theirs) =>
        mine.trim().isNotEmpty ? mine : theirs;
    String? keepOrNull(String? mine, String? theirs) =>
        (mine?.trim().isNotEmpty ?? false) ? mine : theirs;
    String? takeOrNull(String? mine, String? theirs) =>
        (theirs?.trim().isNotEmpty ?? false) ? theirs : mine;

    return InstructorModel(
      id: keep(id, other.id),
      name: keep(name, other.name),
      avatarUrl: keepOrNull(avatarUrl, other.avatarUrl),
      headline: takeOrNull(headline, other.headline),
      bio: takeOrNull(bio, other.bio),
      rating: other.rating ?? rating,
      reviewsCount: other.reviewsCount ?? reviewsCount,
      studentsCount: other.studentsCount ?? studentsCount,
      coursesCount: other.coursesCount ?? coursesCount,
      courses: (other.courses?.isNotEmpty ?? false) ? other.courses : courses,
    );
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
    // `GET /instructors/:id` identifies nobody — the response has no `id` and
    // no `name`. Each embedded course names its teacher, though, which is the
    // same person, so a deep link to this screen still has something to show.
    final teacher = (coursesList == null || coursesList.isEmpty)
        ? null
        : coursesList.first.teacher;

    return InstructorModel(
      id: json['id']?.toString() ?? teacher?.id ?? '',
      name: json['name'] as String? ?? teacher?.name ?? '',
      headline:
          json['headline'] as String? ??
          json['title'] as String? ??
          json['tagline'] as String?,
      // `teacher.image` carries no photo on this endpoint today, but it is
      // the same person and costs nothing to read if it ever does.
      avatarUrl:
          json['image'] as String? ??
          json['avatarUrl'] as String? ??
          json['avatar'] as String? ??
          teacher?.image,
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
