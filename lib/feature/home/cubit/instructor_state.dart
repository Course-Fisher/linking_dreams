part of 'instructor_cubit.dart';

enum InstructorStatus { loading, success, failure }

class InstructorState {
  const InstructorState({
    this.status = InstructorStatus.loading,
    this.instructor,
    this.failure,
  });

  final InstructorStatus status;
  final InstructorModel? instructor;
  final Failure? failure;
}
