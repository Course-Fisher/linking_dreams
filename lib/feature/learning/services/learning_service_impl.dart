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
  Future<Result<List<CertificateModel>>> fetchCertificates() {
    return _apiClient.get<List<CertificateModel>>(
      ApiEndpoints.certificates,
      parser: (json) => parseJsonList(json, CertificateModel.fromJson),
    );
  }
}
