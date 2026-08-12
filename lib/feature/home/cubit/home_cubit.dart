import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'home_state.dart';

/// Orchestrates the Home dashboard. Each section (banners, categories,
/// recommended, popular) is fetched independently and always lands in
/// [HomeState.data] as its own [Result] — one section failing doesn't fail the
/// whole dashboard, and each has its own retry.
class HomeCubit extends AppCubit<HomeState> {
  HomeCubit(this._service) : super(const HomeState());

  final HomeService _service;

  /// Drops the dashboard back to `initial` so the next [ensureLoaded] refetches.
  /// Called on sign-out: this cubit is a singleton, and `recommended` is
  /// personalised, so the next account must not inherit the previous one's feed.
  void reset() => safeEmit(const HomeState());

  /// Loads the dashboard only the first time. Idempotent, so it's safe to call
  /// on every navigation-shell rebuild — mirrors [WishlistCubit.ensureLoaded].
  /// This is what lets the Home and Explore tabs share one fetched dataset
  /// (categories included) instead of each hitting `/categories` separately.
  Future<void> ensureLoaded() async {
    if (state.status != HomeStatus.initial) return;
    await loadDashboard();
  }

  Future<void> loadDashboard() async {
    emit(state.copyWith(status: HomeStatus.loading));

    // Fire together — each call starts as soon as it's invoked, so awaiting
    // them in sequence below still runs concurrently.
    final bannersFuture = _service.fetchBanners();
    final categoriesFuture = _service.fetchCategories();
    final featuredFuture = _service.fetchFeatured();
    final recommendedFuture = _service.fetchRecommended();
    final popularFuture = _service.fetchPopular();

    safeEmit(
      HomeState(
        status: HomeStatus.success,
        data: HomeData(
          banners: await bannersFuture,
          categories: await categoriesFuture,
          featured: await featuredFuture,
          recommended: await recommendedFuture,
          popular: await popularFuture,
        ),
      ),
    );
  }

  Future<void> retryBanners() async {
    final result = await _service.fetchBanners();
    _updateSection(banners: result);
  }

  Future<void> retryCategories() async {
    final result = await _service.fetchCategories();
    _updateSection(categories: result);
  }

  Future<void> retryFeatured() async {
    final result = await _service.fetchFeatured();
    _updateSection(featured: result);
  }

  Future<void> retryRecommended() async {
    final result = await _service.fetchRecommended();
    _updateSection(recommended: result);
  }

  Future<void> retryPopular() async {
    final result = await _service.fetchPopular();
    _updateSection(popular: result);
  }

  void _updateSection({
    Result<List<BannerModel>>? banners,
    Result<List<CategoryModel>>? categories,
    Result<List<CourseModel>>? featured,
    Result<List<CourseModel>>? recommended,
    Result<List<CourseModel>>? popular,
  }) {
    final data = state.data;
    if (data == null) return;
    safeEmit(
      state.copyWith(
        data: data.copyWith(
          banners: banners,
          categories: categories,
          featured: featured,
          recommended: recommended,
          popular: popular,
        ),
      ),
    );
  }
}
