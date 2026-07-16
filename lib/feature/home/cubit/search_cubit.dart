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

  static const _debounceDuration = Duration(milliseconds: 400);

  /// How many courses to fetch — enough to browse the full catalogue when no
  /// query is entered, and to show a generous result set when one is.
  static const _limit = 50;

  /// Fetches the full course list up front so the screen opens with content
  /// instead of an empty prompt. Called once when the screen is created.
  Future<void> loadInitial() async {
    emit(const SearchState(status: SearchStatus.loading));
    await _search('');
  }

  void onQueryChanged(String query) {
    _debounce?.cancel();

    emit(state.copyWith(query: query, status: SearchStatus.loading));
    // Empty query → browse everything again; otherwise search by term.
    _debounce = Timer(_debounceDuration, () => _search(query.trim()));
  }

  void retry() => _search(state.query.trim());

  Future<void> _search(String query) async {
    final result = await _service.searchCourses(
      search: query.isEmpty ? null : query,
      limit: _limit,
    );

    // The query may have changed again while this request was in flight —
    // drop the response rather than clobber a newer, still-loading search.
    if (state.query.trim() != query) return;

    safeEmit(
      result.when(
        success: (data) =>
            state.copyWith(status: SearchStatus.success, results: data),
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
