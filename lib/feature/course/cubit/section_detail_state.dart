part of 'section_detail_cubit.dart';

enum SectionDetailStatus { loading, success, failure }

class SectionDetailState {
  const SectionDetailState({
    this.status = SectionDetailStatus.loading,
    this.section,
    this.lessons = const [],
    this.failure,
  });

  final SectionDetailStatus status;
  final SectionModel? section;
  final List<LessonSummary> lessons;
  final Failure? failure;
}
