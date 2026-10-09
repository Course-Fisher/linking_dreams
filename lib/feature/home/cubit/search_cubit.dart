import 'dart:async';

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'search_state.dart';

/// Drives the course search screen: debounces keystrokes, then calls
/// `GET /courses` via [HomeService.searchCourses].
class SearchCubit extends AppCubit<SearchState> {
  SearchCubit(this._service) : super(const SearchState());

  final HomeService _service;
  Timer? _debounce;

  /// Optional category filter carried in from Explore's "Browse categories"
  /// list — kept across keystrokes so typing narrows within the category.
  int? _categoryId;

  static const _debounceDuration = Duration(milliseconds: 400);

  /// How many courses to fetch — enough to browse the full catalogue when no
  /// query is entered, and to show a generous result set when one is.
  static const _limit = 50;

  /// Fetches the initial course list so the screen opens with content instead
  /// of an empty prompt. Called once when the screen is created. An optional
  /// [query]/[categoryId] pre-seeds the search when arriving from Explore
  /// (a top-search keyword or a browsed category).
  Future<void> loadInitial({String? query, int? categoryId}) async {
    _categoryId = categoryId;
    final seed = query?.trim() ?? '';
    emit(SearchState(status: SearchStatus.loading, query: seed));
    await _search(seed);
  }

  void onQueryChanged(String query) {
    _debounce?.cancel();

    emit(state.copyWith(query: query, status: SearchStatus.loading));
    // Empty query → browse everything again; otherwise search by term.
    _debounce = Timer(_debounceDuration, () => _search(query.trim()));
  }

  /// Re-runs the current query. Returns the in-flight future so a
  /// [RefreshIndicator] can hold its spinner until the results land.
  Future<void> retry() => _search(state.query.trim());

  Future<void> _search(String query) async {
    final result = await _service.searchCourses(
      search: query.isEmpty ? null : query,
      categoryId: _categoryId,
      limit: _limit,
    );

    // The query may have changed again while this request was in flight —
    // drop the response rather than clobber a newer, still-loading search.
    if (state.query.trim() != query) return;

    safeEmit(
      result.when(
        // Search is a discovery surface: a course the admin pulled, or one
        // with no seat left, must not be findable here either.
        success: (data) => state.copyWith(
          status: SearchStatus.success,
          results: data.browsable,
        ),
        failure: (failure) =>
            state.copyWith(status: SearchStatus.failure, failure: failure),
      ),
    );
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
