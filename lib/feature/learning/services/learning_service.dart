import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class LearningService {
  /// `GET /enrollments/history` — the signed-in student's enrollments.
  Future<Result<List<EnrollmentModel>>> fetchMyLearning({
    int page = 1,
    int limit = 20,
  });
}
