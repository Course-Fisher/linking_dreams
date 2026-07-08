import 'dart:async';

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'sections_state.dart';

/// Drives the "all sections" screen for a course: `GET /courses/:id/sections`,
/// debouncing search keystrokes the same way [SearchCubit] does for courses.
class SectionsCubit extends AppCubit<SectionsState> {
  SectionsCubit(this._service) : super(const SectionsState());

  final CourseService _service;
  Timer? _debounce;
  int? _courseId;

  static const _debounceDuration = Duration(milliseconds: 400);

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const SectionsState(status: SectionsStatus.loading));
    await _fetch();
  }

  void onQueryChanged(String query) {
    _debounce?.cancel();
    emit(state.copyWith(query: query, status: SectionsStatus.loading));
    _debounce = Timer(_debounceDuration, _fetch);
  }

  Future<void> retry() => _fetch();

  Future<void> _fetch() async {
    final courseId = _courseId;
    if (courseId == null) return;

    final query = state.query.trim();
    final result = await _service.fetchSections(
      courseId,
      search: query.isEmpty ? null : query,
    );

    // Drop stale responses from a superseded search.
    if (state.query.trim() != query) return;

    safeEmit(
      result.when(
        success: (sections) => state.copyWith(
          status: SectionsStatus.success,
          sections: sections,
        ),
        failure: (failure) => state.copyWith(
          status: SectionsStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
