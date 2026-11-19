import '../../../core/index.dart';
import 'banner_model.dart';
import 'category_model.dart';
import 'showcase_model.dart';

/// Aggregate payload backing the Home dashboard. Each section is fetched and
/// fails independently — one endpoint erroring (e.g. a 500 on
/// `/courses/showcase`) doesn't take down the rest of the page, it just
/// shows a retry for that section.
class HomeData {
  const HomeData({
    required this.banners,
    required this.categories,
    required this.showcase,
  });

  final Result<List<BannerModel>> banners;
  final Result<List<CategoryModel>> categories;

  /// The course rails, from `GET /courses/showcase` — what to call each rail
  /// and what goes in it are both the backend's call.
  final Result<ShowcaseModel> showcase;

  HomeData copyWith({
    Result<List<BannerModel>>? banners,
    Result<List<CategoryModel>>? categories,
    Result<ShowcaseModel>? showcase,
  }) {
    return HomeData(
      banners: banners ?? this.banners,
      categories: categories ?? this.categories,
      showcase: showcase ?? this.showcase,
    );
  }
}
