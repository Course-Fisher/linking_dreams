import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class HomeService {
  /// Loads the data backing the Home dashboard.
  Future<Result<HomeData>> fetchDashboard();
}
