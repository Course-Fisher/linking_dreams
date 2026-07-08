part of 'lesson_detail_cubit.dart';

enum LessonDetailStatus { loading, success, failure }

class LessonDetailState {
  const LessonDetailState({
    this.status = LessonDetailStatus.loading,
    this.lesson,
    this.failure,
  });

  final LessonDetailStatus status;
  final LessonModel? lesson;
  final Failure? failure;
}
