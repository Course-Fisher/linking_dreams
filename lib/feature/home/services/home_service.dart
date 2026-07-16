import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class HomeService {
  Future<Result<List<BannerModel>>> fetchBanners();
  Future<Result<List<CategoryModel>>> fetchCategories();
  Future<Result<List<CourseModel>>> fetchRecommended();
  Future<Result<List<CourseModel>>> fetchPopular();

  /// `GET /courses?isFeatured=true` — the featured/highlighted courses shown in
  /// the large-photo "Featured courses" rail on Home.
  Future<Result<List<CourseModel>>> fetchFeatured();

  /// `GET /courses/:id` — full course detail, including its published
  /// sections. Fails with a 404-mapped [Failure] if not found/unpublished.
  Future<Result<CourseModel>> fetchCourseDetail(int id);

  /// `GET /courses` — browse/search published courses.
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
  });
}
