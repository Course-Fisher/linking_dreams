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
          results: _ranked(data.browsable, query),
        ),
        failure: (failure) =>
            state.copyWith(status: SearchStatus.failure, failure: failure),
      ),
    );
  }

  /// [courses] ordered by how well they actually match [query].
  ///
  /// `GET /courses?search=` is a plain substring match spread across the
  /// title, the description, the category and the teacher, and it cannot
  /// rank. Verified live: `search=design` returns **six of the seven**
  /// courses, because PTE Academic's description contains the word
  /// "designed" — so the course a student actually typed for can arrive
  /// below four it has nothing to do with.
  ///
  /// Bucketed, not `List.sort`: Dart's sort isn't stable, and a result list
  /// that reshuffles between two identical searches is a visible bug.
  /// Weak matches are ranked last rather than dropped — a description is a
  /// legitimate place to find a course, it just isn't the best one.
  static List<CourseModel> _ranked(List<CourseModel> courses, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return courses;
    final exact = <CourseModel>[];
    final titleStarts = <CourseModel>[];
    final titleContains = <CourseModel>[];
    final category = <CourseModel>[];
    final teacher = <CourseModel>[];
    final rest = <CourseModel>[];
    for (final course in courses) {
      final title = course.title.trim().toLowerCase();
      if (title == q) {
        exact.add(course);
      } else if (title.startsWith(q)) {
        titleStarts.add(course);
      } else if (title.contains(q)) {
        titleContains.add(course);
      } else if ((course.category?.title ?? '').toLowerCase().contains(q)) {
        category.add(course);
      } else if ((course.teacher?.name ?? '').toLowerCase().contains(q)) {
        teacher.add(course);
      } else {
        rest.add(course);
      }
    }
    return [
      ...exact,
      ...titleStarts,
      ...titleContains,
      ...category,
      ...teacher,
      ...rest,
    ];
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
