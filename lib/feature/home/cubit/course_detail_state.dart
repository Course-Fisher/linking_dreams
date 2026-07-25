part of 'course_detail_cubit.dart';

enum CourseDetailStatus { loading, success, failure }

class CourseDetailState {
  const CourseDetailState({
    this.status = CourseDetailStatus.loading,
    this.course,
    this.failure,
    this.isLoggedIn = false,
    this.enrollment,
    this.relatedCourses = const [],
  });

  final CourseDetailStatus status;
  final CourseModel? course;
  final Failure? failure;

  /// Whether a real account is signed in (guests are not).
  final bool isLoggedIn;

  /// The caller's enrollment for this course, when signed in and enrolled.
  final EnrollmentModel? enrollment;

  /// "Students also bought", from `GET /courses/:id/related`.
  final List<CourseModel> relatedCourses;

  /// Course content (sections/lessons) is accessible once signed in.
  bool get contentUnlocked => isLoggedIn;

  /// The "Explore" extras unlock once the student owns the course.
  ///
  /// The preview endpoint's `myEnrollmentStatus` is authoritative; the legacy
  /// enrollment lookup is kept as a fallback for responses that omit it.
  bool get hasPurchased {
    if (course?.myEnrollmentStatus.isActive ?? false) return true;
    final e = enrollment;
    if (e == null) return false;
    final paid =
        e.accessType == AccessType.full || e.accessType == AccessType.partial;
    return paid && (e.isActive || e.isCompleted);
  }

  /// An order exists but the gateway hasn't confirmed it yet — the CTA shows
  /// "Payment processing" instead of offering to enroll again.
  bool get isPaymentPending =>
      !hasPurchased && (course?.myEnrollmentStatus.isPaymentPending ?? false);
}
