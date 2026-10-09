import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class LearningService {
  /// `GET /enrollments/history` — the signed-in student's enrollments.
  Future<Result<List<EnrollmentModel>>> fetchMyLearning({
    int page = 1,
    int limit = 20,
  });

  /// `GET /enrollments/course/:courseId` — the caller's enrollment for one
  /// course, or `null` when they have none (the backend says `404`).
  ///
  /// The course page's fallback for when the preview's `myEnrollmentStatus`
  /// doesn't admit to an enrollment that `POST /enrollments/intent` then
  /// rejects as a duplicate.
  Future<Result<EnrollmentModel?>> fetchCourseEnrollment(int courseId);

  /// `GET /certificates` — every certificate issued to the signed-in student.
  Future<Result<List<CertificateModel>>> fetchCertificates();
}
