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

  void onQueryChanged(String query) {
    _debounce?.cancel();

    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      emit(const SearchState());
      return;
    }

    emit(state.copyWith(query: query, status: SearchStatus.loading));
    _debounce = Timer(_debounceDuration, () => _search(trimmed));
  }

  void retry() {
    final trimmed = state.query.trim();
    if (trimmed.isNotEmpty) _search(trimmed);
  }

  Future<void> _search(String query) async {
    final result = await _service.searchCourses(search: query);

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
