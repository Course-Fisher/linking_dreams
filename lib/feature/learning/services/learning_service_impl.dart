import '../../../core/index.dart';
import '../models/index.dart';
import 'learning_service.dart';

class LearningServiceImpl implements LearningService {
  const LearningServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<EnrollmentModel>>> fetchMyLearning({
    int page = 1,
    int limit = 20,
  }) {
    return _apiClient.get<List<EnrollmentModel>>(
      ApiEndpoints.enrollmentsHistory,
      queryParameters: {'page': page, 'limit': limit},
      parser: (json) => parseJsonList(json, EnrollmentModel.fromJson),
    );
  }

  @override
  Future<Result<EnrollmentModel?>> fetchCourseEnrollment(int courseId) async {
    final result = await _apiClient.get<EnrollmentModel?>(
      ApiEndpoints.enrollmentByCourse(courseId),
      // Matched as a bare `Map` rather than `Map<String, dynamic>`: a re-spread
      // or cached body arrives as `Map<dynamic, dynamic>` and would silently
      // read back as "no enrollment" — the very failure this call exists to fix.
      parser: (json) =>
          json is Map ? EnrollmentModel.fromJson(Map.from(json)) : null,
    );
    // "Not enrolled" comes back as a 404 — surface it as no enrollment, not an
    // error, so the detail screen can just treat it as un-purchased.
    return result.when(
      success: Result<EnrollmentModel?>.success,
      failure: (failure) => failure is NotFoundFailure
          ? const Result<EnrollmentModel?>.success(null)
          : result,
    );
  }

  @override
  Future<Result<List<CertificateModel>>> fetchCertificates() {
    return _apiClient.get<List<CertificateModel>>(
      ApiEndpoints.certificates,
      parser: (json) => parseJsonList(json, CertificateModel.fromJson),
    );
  }
}
