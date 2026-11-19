part of 'sections_cubit.dart';

enum SectionsStatus { loading, success, failure }

class SectionsState {
  const SectionsState({
    this.status = SectionsStatus.loading,
    this.query = '',
    this.sections = const [],
    this.failure,
  });

  final SectionsStatus status;
  final String query;
  final List<SectionModel> sections;
  final Failure? failure;

  SectionsState copyWith({
    SectionsStatus? status,
    String? query,
    List<SectionModel>? sections,
    Failure? failure,
  }) {
    return SectionsState(
      status: status ?? this.status,
      query: query ?? this.query,
      sections: sections ?? this.sections,
      failure: failure ?? this.failure,
    );
  }
}
