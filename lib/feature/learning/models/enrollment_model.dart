import '../../home/models/index.dart';

/// Which slice of a course an enrollment unlocks — see the content-access model
/// in `docs/student_api.md` §6.
enum AccessType { free, partial, full, unknown }

/// Enrollment lifecycle status. Access is granted while `active`/`completed`.
enum EnrollmentStatus { active, completed, cancelled, refunded, unknown }

AccessType _accessFromJson(String? value) => switch (value) {
  'free' => AccessType.free,
  'partial' => AccessType.partial,
  'full' => AccessType.full,
  _ => AccessType.unknown,
};

EnrollmentStatus _statusFromJson(String? value) => switch (value) {
  'active' => EnrollmentStatus.active,
  'completed' => EnrollmentStatus.completed,
  'cancelled' => EnrollmentStatus.cancelled,
  'refunded' => EnrollmentStatus.refunded,
  _ => EnrollmentStatus.unknown,
};

/// Module-level progress for an enrollment, sent as the `progress` object of
/// `GET /enrollments/history`:
///
/// ```json
/// "progress": {
///   "totalModules": 11, "completedModules": 0, "progressPercent": 0,
///   "unlockedModules": 11, "hasLockedModules": false
/// }
/// ```
class EnrollmentProgress {
  const EnrollmentProgress({
    this.totalModules = 0,
    this.completedModules = 0,
    this.progressPercent = 0,
    this.unlockedModules = 0,
    this.hasLockedModules = false,
  });

  final int totalModules;
  final int completedModules;

  /// Completion as sent by the backend, on a 0–100 scale.
  final double progressPercent;

  /// How many modules the student's [AccessType] currently unlocks.
  final int unlockedModules;

  /// True when part of the curriculum is still gated (a `partial` enrollment).
  final bool hasLockedModules;

  /// Completion as a 0–1 fraction, which is what progress bars want.
  double get fraction => (progressPercent / 100).clamp(0.0, 1.0);

  factory EnrollmentProgress.fromJson(Map<String, dynamic> json) {
    return EnrollmentProgress(
      totalModules: json['totalModules'] as int? ?? 0,
      completedModules: json['completedModules'] as int? ?? 0,
      progressPercent: (json['progressPercent'] as num?)?.toDouble() ?? 0,
      unlockedModules: json['unlockedModules'] as int? ?? 0,
      hasLockedModules: json['hasLockedModules'] as bool? ?? false,
    );
  }

  /// Builds progress from a bare number, which is how `progress` used to
  /// arrive (and may still, from `GET /enrollments/:id`). Accepts either a
  /// 0–1 fraction or a 0–100 percentage; the module counts stay unknown.
  factory EnrollmentProgress.fromScalar(num value) {
    final v = value.toDouble();
    return EnrollmentProgress(
      progressPercent: (v > 1 ? v : v * 100).clamp(0, 100),
    );
  }
}

/// A student's enrollment in a course, as returned by
/// `GET /enrollments/history` and `GET /enrollments/:id`.
///
/// Parsed defensively: `progress` is an object on `history` but may still be a
/// bare number elsewhere, and the embedded `course` is a trimmed summary
/// (id/title/slug/thumbnail/teacher) rather than a full course.
class EnrollmentModel {
  const EnrollmentModel({
    required this.id,
    required this.accessType,
    required this.status,
    this.course,
    this.courseId,
    this.progress,
    this.pricePaid,
    this.enrolledAt,
    this.completedAt,
  });

  final int id;
  final AccessType accessType;
  final EnrollmentStatus status;
  final CourseModel? course;

  /// Present even when [course] isn't, so the player is still reachable.
  final int? courseId;

  /// Module completion, or null when the backend didn't send progress.
  final EnrollmentProgress? progress;

  /// What the student actually paid, as a decimal string (e.g. `"249.99"`).
  final String? pricePaid;

  final DateTime? enrolledAt;
  final DateTime? completedAt;

  /// Completion on a 0–1 scale — 0 when progress is absent.
  double get progressFraction => progress?.fraction ?? 0;

  bool get isCompleted =>
      status == EnrollmentStatus.completed || progressFraction >= 1.0;

  bool get isActive => status == EnrollmentStatus.active && !isCompleted;

  factory EnrollmentModel.fromJson(Map<String, dynamic> json) {
    // Nested objects are matched as a bare `Map` rather than
    // `Map<String, dynamic>`: a freshly decoded body gives the latter, but a
    // cached or re-spread map arrives as `Map<dynamic, dynamic>` and would
    // silently fall through to null instead of parsing.
    final rawCourse = json['course'];
    final course = rawCourse is Map
        ? Map<String, dynamic>.from(rawCourse)
        : null;

    return EnrollmentModel(
      id: json['id'] as int? ?? 0,
      accessType: _accessFromJson(json['accessType'] as String?),
      status: _statusFromJson(json['status'] as String?),
      course: course == null ? null : CourseModel.fromJson(course),
      // The course object may be trimmed or absent; the top-level id isn't.
      courseId: json['courseId'] as int? ?? course?['id'] as int?,
      progress: switch (json['progress']) {
        final Map<dynamic, dynamic> m => EnrollmentProgress.fromJson(
          Map<String, dynamic>.from(m),
        ),
        final num n => EnrollmentProgress.fromScalar(n),
        _ => null,
      },
      pricePaid: json['pricePaid']?.toString(),
      // `enrolledAt` is what history sends; `createdAt` is the older key.
      enrolledAt: _dateOrNull(json['enrolledAt'] ?? json['createdAt']),
      completedAt: _dateOrNull(json['completedAt']),
    );
  }
}

DateTime? _dateOrNull(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;
