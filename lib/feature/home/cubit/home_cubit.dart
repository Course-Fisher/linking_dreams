import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'home_state.dart';

class HomeCubit extends AppCubit<HomeState> {
  HomeCubit(this._service) : super(const HomeState());

  final HomeService _service;

  void reset() => safeEmit(const HomeState());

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

  Future<void> refreshForPreferences() async {
    if (state.status == HomeStatus.initial) return;
    final categoryId = state.selectedCategoryId;
    safeEmit(state.copyWith(isShowcaseLoading: true));
    final result = await _service.fetchShowcase(categoryId: categoryId);
    if (isClosed) return;
    // A chip tapped meanwhile owns the showcase (and the loading flag) now.
    if (state.selectedCategoryId != categoryId) return;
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
