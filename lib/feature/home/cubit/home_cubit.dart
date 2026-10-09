import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'home_state.dart';

/// Orchestrates the Home dashboard. Each section (banners, categories, the
/// showcase rails) is fetched independently and always lands in
/// [HomeState.data] as its own [Result] — one section failing doesn't fail the
/// whole dashboard, and each has its own retry.
class HomeCubit extends AppCubit<HomeState> {
  HomeCubit(this._service) : super(const HomeState());

  final HomeService _service;

  /// Drops the dashboard back to `initial` so the next [ensureLoaded] refetches.
  /// Called on sign-out: this cubit is a singleton, and the showcase is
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
    final showcaseFuture = _service.fetchShowcase(
      categoryId: state.selectedCategoryId,
    );

    safeEmit(
      state.copyWith(
        status: HomeStatus.success,
        isShowcaseLoading: false,
        data: HomeData(
          banners: await bannersFuture,
          categories: await categoriesFuture,
          showcase: await showcaseFuture,
        ),
      ),
    );
  }

  /// Picks a category chip (null for "all") and re-fetches the showcase for
  /// it: the backend builds "Popular in PTE" / "Top courses in PTE" from
  /// `categoryId`, so a chip change is a server round-trip, not a local filter.
  /// Tapping the selected chip again clears it.
  Future<void> selectCategory(int? categoryId) async {
    final next = categoryId == state.selectedCategoryId ? null : categoryId;
    safeEmit(
      state.copyWith(selectedCategoryId: () => next, isShowcaseLoading: true),
    );
    final result = await _service.fetchShowcase(categoryId: next);
    if (isClosed) return;
    // A slower earlier fetch must not overwrite a newer choice.
    if (state.selectedCategoryId != next) return;
    safeEmit(state.copyWith(isShowcaseLoading: false));
    _updateSection(showcase: result);
  }

  Future<void> retryBanners() async {
    final result = await _service.fetchBanners();
    _updateSection(banners: result);
  }

  Future<void> retryCategories() async {
    final result = await _service.fetchCategories();
    _updateSection(categories: result);
  }

  Future<void> retryShowcase() async {
    safeEmit(state.copyWith(isShowcaseLoading: true));
    final result = await _service.fetchShowcase(
      categoryId: state.selectedCategoryId,
    );
    if (isClosed) return;
    safeEmit(state.copyWith(isShowcaseLoading: false));
    _updateSection(showcase: result);
  }

  void _updateSection({
    Result<List<BannerModel>>? banners,
    Result<List<CategoryModel>>? categories,
    Result<ShowcaseModel>? showcase,
  }) {
    final data = state.data;
    if (data == null) return;
    safeEmit(
      state.copyWith(
        data: data.copyWith(
          banners: banners,
          categories: categories,
          showcase: showcase,
        ),
      ),
    );
  }
}
