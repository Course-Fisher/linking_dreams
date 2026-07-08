import 'package:linking_dreams/core/index.dart';
import 'package:linking_dreams/demo_data.dart';
import 'package:linking_dreams/feature/index.dart';

class HomeServiceImpl implements HomeService {
  const HomeServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<BannerModel>>> fetchBanners() async {
    // TODO: Remove the demo-data fallback once `GET /banners` returns real data.
    final result = await _apiClient.get<List<BannerModel>>(
      ApiEndpoints.banners,
      parser: (json) => parseJsonList(json, BannerModel.fromJson),
    );
    return result.when(
      success: (data) =>
          data.isEmpty ? Result.success(demoBanners) : Result.success(data),
      failure: (_) => Result.success(demoBanners),
    );
  }

  @override
  Future<Result<List<CategoryModel>>> fetchCategories() {
    return _apiClient.get<List<CategoryModel>>(
      ApiEndpoints.categories,
      parser: (json) => parseJsonList(json, CategoryModel.fromJson),
    );
  }

  @override
  Future<Result<List<CourseModel>>> fetchRecommended() {
    return _apiClient.get<List<CourseModel>>(
      ApiEndpoints.coursesRecommended,
      parser: (json) => parseJsonList(json, CourseModel.fromJson),
    );
  }

  @override
  Future<Result<List<CourseModel>>> fetchPopular() {
    return _apiClient.get<List<CourseModel>>(
      ApiEndpoints.courses,
      queryParameters: const {'sortBy': 'popular', 'limit': 10},
      parser: (json) => parseJsonList(json, CourseModel.fromJson),
    );
  }

  @override
  Future<Result<CourseModel>> fetchCourseDetail(int id) {
    return _apiClient.get<CourseModel>(
      ApiEndpoints.courseDetail(id),
      parser: (json) => CourseModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<CourseModel>>> searchCourses({
    String? search,
    int? categoryId,
    bool? isFeatured,
    CourseLevel? level,
    CourseType? type,
    String? sortBy,
    double? minPrice,
    double? maxPrice,
    double? minRating,
    int page = 1,
    int limit = 10,
  }) {
    return _apiClient.get<List<CourseModel>>(
      ApiEndpoints.courses,
      queryParameters: {
        'search': ?search,
        'categoryId': ?categoryId,
        'isFeatured': ?isFeatured,
        'level': ?level?.name,
        'type': ?type?.name,
        'sortBy': ?sortBy,
        'minPrice': ?minPrice,
        'maxPrice': ?maxPrice,
        'minRating': ?minRating,
        'page': page,
        'limit': limit,
      },
      parser: (json) => parseJsonList(json, CourseModel.fromJson),
    );
  }
}
