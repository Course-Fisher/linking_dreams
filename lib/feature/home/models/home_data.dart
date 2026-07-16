import '../../../core/index.dart';
import 'banner_model.dart';
import 'category_model.dart';
import 'course_model.dart';

/// Aggregate payload backing the Home dashboard. Each section is fetched and
/// fails independently — one endpoint erroring (e.g. a 500 on
/// `/courses/recommended`) doesn't take down the rest of the page, it just
/// shows a retry for that section.
class HomeData {
  const HomeData({
    required this.banners,
    required this.categories,
    required this.featured,
    required this.recommended,
    required this.popular,
  });

  final Result<List<BannerModel>> banners;
  final Result<List<CategoryModel>> categories;

  /// Featured/highlighted courses (`isFeatured == true`) — shown in the
  /// large-photo "Featured courses" rail.
  final Result<List<CourseModel>> featured;
  final Result<List<CourseModel>> recommended;
  final Result<List<CourseModel>> popular;

  HomeData copyWith({
    Result<List<BannerModel>>? banners,
    Result<List<CategoryModel>>? categories,
    Result<List<CourseModel>>? featured,
    Result<List<CourseModel>>? recommended,
    Result<List<CourseModel>>? popular,
  }) {
    return HomeData(
      banners: banners ?? this.banners,
      categories: categories ?? this.categories,
      featured: featured ?? this.featured,
      recommended: recommended ?? this.recommended,
      popular: popular ?? this.popular,
    );
  }
}
