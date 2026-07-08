part of 'search_cubit.dart';

enum SearchStatus { idle, loading, success, failure }

class SearchState {
  const SearchState({
    this.query = '',
    this.status = SearchStatus.idle,
    this.results = const [],
    this.failure,
  });

  final String query;
  final SearchStatus status;
  final List<CourseModel> results;
  final Failure? failure;

  SearchState copyWith({
    String? query,
    SearchStatus? status,
    List<CourseModel>? results,
    Failure? failure,
  }) {
    return SearchState(
      query: query ?? this.query,
      status: status ?? this.status,
      results: results ?? this.results,
      failure: failure ?? this.failure,
    );
  }
}
