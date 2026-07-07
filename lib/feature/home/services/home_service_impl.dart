import 'package:linking_dreams/core/index.dart';
import 'package:linking_dreams/feature/index.dart';

class HomeServiceImpl implements HomeService {
  const HomeServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<HomeData>> fetchDashboard() {
    return _apiClient.get<HomeData>(
      ApiEndpoints.dashboard,
      parser: (json) => HomeData.fromJson(json as Map<String, dynamic>),
    );
  }
}
