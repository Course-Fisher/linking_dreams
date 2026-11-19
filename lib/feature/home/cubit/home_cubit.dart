import '../../../core/index.dart';
import '../../auth/cubit/auth_cubit.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'home_state.dart';

/// Orchestrates the Home dashboard. Each section (banners, categories, the
/// showcase rails) is fetched independently and always lands in
/// [HomeState.data] as its own [Result] — one section failing doesn't fail the
/// whole dashboard, and each has its own retry.
///
/// ## Why it watches the session
/// The showcase is personalised — `recommended` is built from the student's
/// saved interests, and `interests[]` comes back on the same payload. So the
/// feed belongs to an *account*, and this is a singleton that outlives any
/// one of them. Signing in used to leave the guest's feed on screen (and the
/// interest chips empty) until a manual pull-to-refresh, because the only
/// thing that ever cleared the cache was an explicit [reset] on sign-out.
/// [ensureLoaded] now checks the account on every call and drops the cache
/// itself, rather than depending on someone remembering to call [reset] at
/// every exit.
///
/// Editing interests is the other half of the same invariant and *cannot* be
/// observed from here — the account doesn't change. `PreferencesScreen` calls
/// [refreshForPreferences] after a successful save; anything new that writes
/// `PUT /students/me/preferences` has to do the same.
class HomeCubit extends AppCubit<HomeState> {
  HomeCubit(this._service, this._auth) : super(const HomeState()) {
    _accountId = _currentAccountId;
  }

  final HomeService _service;
  final AuthCubit _auth;

  /// The account the cached dashboard was fetched for. Null for guests and
  /// signed-out sessions, which share one (unpersonalised) feed.
  String? _accountId;

  String? get _currentAccountId =>
      _auth.state.isAuthenticated ? _auth.state.user?.id : null;

  /// Drops the dashboard back to `initial` so the next [ensureLoaded] refetches.
  /// This cubit is a singleton and the showcase is personalised, so the next
  /// account must not inherit the previous one's feed.
  void reset() => safeEmit(const HomeState());

  /// Loads the dashboard the first time, and again whenever the session has
  /// moved to a different account since the last fetch. Idempotent otherwise,
  /// so it's safe to call on every navigation-shell rebuild — mirrors
  /// [WishlistCubit.ensureLoaded]. This is what lets the Home and Explore tabs
  /// share one fetched dataset (categories included) instead of each hitting
  /// `/categories` separately.
  ///
  /// The account check lives **here** rather than in a listener on
  /// `AuthCubit.stream`, deliberately. The router listens to that same stream
  /// and subscribed first, so it has already rebuilt the shell — and this
  /// method has already run and no-opped against the previous account's
  /// data — by the time any listener of ours would fire. Doing the check on
  /// the way in makes the order irrelevant: whoever asks for the dashboard
  /// gets one that belongs to the current session.
  Future<void> ensureLoaded() async {
    // `isAwaitingProfile` — authenticated but the user object hasn't landed
    // yet — reads as "account null", which would reset twice: once to the
    // guest feed and once to the real one. Compare ids, not the whole state:
    // a token refresh or an avatar edit emits too, and neither should throw
    // the dashboard back to a skeleton.
    if (!_auth.state.isAwaitingProfile && _accountId != _currentAccountId) {
      _accountId = _currentAccountId;
      reset();
    }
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
