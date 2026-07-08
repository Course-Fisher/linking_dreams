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

/// A student's enrollment in a course, as returned by
/// `GET /enrollments/history` and `GET /enrollments/:id`.
///
/// The backend's exact enrollment shape isn't fully documented, so the course
/// and progress fields are parsed defensively.
class EnrollmentModel {
  const EnrollmentModel({
    required this.id,
    required this.accessType,
    required this.status,
    this.course,
    this.progress,
    this.enrolledAt,
  });

  final int id;
  final AccessType accessType;
  final EnrollmentStatus status;
  final CourseModel? course;

  /// Completion fraction 0–1, or null when the backend didn't send progress.
  final double? progress;
  final DateTime? enrolledAt;

  bool get isCompleted =>
      status == EnrollmentStatus.completed || (progress ?? 0) >= 1.0;

  bool get isActive => status == EnrollmentStatus.active && !isCompleted;

  factory EnrollmentModel.fromJson(Map<String, dynamic> json) {
    // Progress may arrive as a 0–1 fraction or a 0–100 percentage.
    final rawProgress = (json['progress'] as num?)?.toDouble();
    final progress = rawProgress == null
        ? null
        : (rawProgress > 1 ? rawProgress / 100 : rawProgress).clamp(0.0, 1.0);

    return EnrollmentModel(
      id: json['id'] as int? ?? 0,
      accessType: _accessFromJson(json['accessType'] as String?),
      status: _statusFromJson(json['status'] as String?),
      course: json['course'] is Map<String, dynamic>
          ? CourseModel.fromJson(json['course'] as Map<String, dynamic>)
          : null,
      progress: progress,
      enrolledAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
