part of 'course_detail_cubit.dart';

enum CourseDetailStatus { loading, success, failure }

class CourseDetailState {
  const CourseDetailState({
    this.status = CourseDetailStatus.loading,
    this.course,
    this.failure,
    this.isLoggedIn = false,
    this.enrollment,
  });

  final CourseDetailStatus status;
  final CourseModel? course;
  final Failure? failure;

  /// Whether a real account is signed in (guests are not).
  final bool isLoggedIn;

  /// The caller's enrollment for this course, when signed in and enrolled.
  final EnrollmentModel? enrollment;

  /// Course content (sections/lessons) is accessible once signed in.
  bool get contentUnlocked => isLoggedIn;

  /// The "Explore" extras unlock once the student has a paid, active
  /// enrollment (full or partial access) — i.e. after purchase.
  bool get hasPurchased {
    final e = enrollment;
    if (e == null) return false;
    final paid =
        e.accessType == AccessType.full || e.accessType == AccessType.partial;
    return paid && (e.isActive || e.isCompleted);
  }
}
