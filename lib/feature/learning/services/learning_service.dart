import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class LearningService {
  /// `GET /enrollments/history` — the signed-in student's enrollments.
  Future<Result<List<EnrollmentModel>>> fetchMyLearning({
    int page = 1,
    int limit = 20,
  });

  /// `GET /enrollments/course/:courseId` — the caller's enrollment for a
  /// course, or `null` when they aren't enrolled (a 404 maps to `null`).
  Future<Result<EnrollmentModel?>> fetchCourseEnrollment(int courseId);
}
