import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/index.dart';

class HomeServiceImpl implements HomeService {
  const HomeServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<BannerModel>>> fetchBanners() {
    return _apiClient.get<List<BannerModel>>(
      ApiEndpoints.banners,
      parser: (json) => parseJsonList(json, BannerModel.fromJson),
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
  Future<Result<List<CourseModel>>> fetchFeatured() {
    // No server-side filter — fetch the course list and keep the ones flagged
    // `isFeatured` (parsed from `isFeatured: json['isFeatured'] ?? false`).
    return _apiClient.get<List<CourseModel>>(
      ApiEndpoints.courses,
      queryParameters: const {'limit': 20},
      parser: (json) => parseJsonList(
        json,
        CourseModel.fromJson,
      ).where((course) => course.isFeatured).toList(),
    );
  }

  @override
  Future<Result<ShowcaseModel>> fetchShowcase({int? categoryId}) async {
    final result = await _apiClient.get<ShowcaseModel>(
      ApiEndpoints.coursesShowcase,
      queryParameters: {'categoryId': ?categoryId},
      parser: (json) {
        final map = json as Map<String, dynamic>;
        final body = map['data'] is Map<String, dynamic>
            ? map['data'] as Map<String, dynamic>
            : map;
        return ShowcaseModel.fromJson(body);
      },
    );
    // A backend that doesn't serve `/showcase` yet answers 404 — compose the
    // same page from the rails it does serve rather than drawing nothing.
    if (result case ResultFailure(
      :final failure,
    ) when failure is ServerFailure && failure.statusCode == 404) {
      final recommended = fetchRecommended();
      final popular = fetchPopular();
      final featured = fetchFeatured();
      return Result.success(
        ShowcaseModel.legacy(
          recommended: (await recommended).dataOrNull ?? const [],
          popular: (await popular).dataOrNull ?? const [],
          featured: (await featured).dataOrNull ?? const [],
        ),
      );
    }
    return result;
  }

  @override
  Future<Result<InstructorModel>> fetchInstructor(String id) {
    return _apiClient.get<InstructorModel>(
      ApiEndpoints.instructor(id),
      parser: (json) => InstructorModel.fromJson(json as Map<String, dynamic>),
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
  Future<Result<List<CourseModel>>> fetchRelatedCourses(int id) {
    return _apiClient.get<List<CourseModel>>(
      ApiEndpoints.courseRelated(id),
      parser: (json) => parseJsonList(json, CourseModel.fromJson),
    );
  }

  @override
  Future<Result<List<CourseModuleModel>>> fetchCourseModules(int id) {
    return _apiClient.get<List<CourseModuleModel>>(
      ApiEndpoints.courseModules(id),
      parser: (json) => parseJsonList(json, CourseModuleModel.fromJson),
    );
  }

  @override
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  }) {
    return _apiClient.get<CourseModuleModel>(
      ApiEndpoints.courseModuleDetail(courseId, moduleId),
      parser: (json) =>
          CourseModuleModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<CourseBundleModel>>> fetchCourseBundles(int id) {
    return _apiClient.get<List<CourseBundleModel>>(
      ApiEndpoints.courseBundles(id),
      parser: (json) => parseJsonList(json, CourseBundleModel.fromJson),
    );
  }

  @override
  Future<Result<ModuleOfferResponse>> respondToOffer({
    required int courseId,
    required int moduleId,
    String? choiceId,
  }) {
    return _apiClient.post<ModuleOfferResponse>(
      ApiEndpoints.moduleRespond(courseId, moduleId),
      // A plain acknowledgement posts nothing; a `choices` card names the
      // option the student picked by its own id.
      data: choiceId == null ? null : {'choiceId': choiceId},
      parser: (json) => ModuleOfferResponse.fromJson(
        // The row is returned bare, but tolerate a {data: …} envelope.
        (json is Map<String, dynamic> && json['data'] is Map<String, dynamic>
                ? json['data']
                : json)
            as Map<String, dynamic>,
      ),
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
