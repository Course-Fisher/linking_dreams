import '../../../core/index.dart';
import '../models/index.dart';
import 'advertisement_service.dart';

class AdvertisementServiceImpl implements AdvertisementService {
  const AdvertisementServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  /// The server rejects anything above 100 with a `400`, so clamp rather than
  /// let a caller's optimistic page size turn into a failed section.
  static const int _maxLimit = 100;

  @override
  Future<Result<AdvertisementPage>> fetchAdvertisements({
    int page = 1,
    int limit = 100,
  }) {
    return _apiClient.get<AdvertisementPage>(
      ApiEndpoints.advertisements,
      queryParameters: {
        'page': page < 1 ? 1 : page,
        'limit': limit.clamp(1, _maxLimit),
      },
      parser: AdvertisementPage.fromJson,
    );
  }

  @override
  Future<Result<AdvertisementModel>> fetchAdvertisement(int id) {
    return _apiClient.get<AdvertisementModel>(
      ApiEndpoints.advertisement(id),
      parser: (json) {
        // Bare object today; unwrapped defensively in case it ever gains the
        // `{ data: … }` envelope the list endpoint already uses.
        final map = json is Map ? Map<String, dynamic>.from(json) : null;
        final body = map?['data'] ?? map;
        return AdvertisementModel.fromJson(
          Map<String, dynamic>.from(body as Map),
        );
      },
    );
  }
}
