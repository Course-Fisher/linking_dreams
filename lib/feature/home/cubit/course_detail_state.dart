part of 'course_detail_cubit.dart';

enum CourseDetailStatus { loading, success, failure }

class CourseDetailState {
  const CourseDetailState({
    this.status = CourseDetailStatus.loading,
    this.course,
    this.failure,
  });

  final CourseDetailStatus status;
  final CourseModel? course;
  final Failure? failure;
}
