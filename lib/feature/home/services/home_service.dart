import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class HomeService {
  Future<Result<List<BannerModel>>> fetchBanners();
  Future<Result<List<CategoryModel>>> fetchCategories();
  Future<Result<List<CourseModel>>> fetchRecommended();
  Future<Result<List<CourseModel>>> fetchPopular();
}
