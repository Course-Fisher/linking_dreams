part of 'my_learning_cubit.dart';

enum MyLearningStatus { initial, loading, success, failure }

enum LearningFilter { all, inProgress, completed }

class MyLearningState {
  const MyLearningState({
    this.status = MyLearningStatus.initial,
    this.enrollments = const [],
    this.filter = LearningFilter.all,
    this.failure,
  });

  final MyLearningStatus status;
  final List<EnrollmentModel> enrollments;
  final LearningFilter filter;
  final Failure? failure;

  /// Enrollments matching the active filter tab.
  List<EnrollmentModel> get visible => switch (filter) {
    LearningFilter.all => enrollments,
    LearningFilter.inProgress =>
      enrollments.where((e) => e.isActive).toList(),
    LearningFilter.completed =>
      enrollments.where((e) => e.isCompleted).toList(),
  };

  int get inProgressCount => enrollments.where((e) => e.isActive).length;
  int get completedCount => enrollments.where((e) => e.isCompleted).length;

  /// The best candidate to resume: the active enrollment with the most
  /// progress (so "Continue learning" points somewhere meaningful).
  EnrollmentModel? get continueLearning {
    final active = enrollments.where((e) => e.isActive).toList()
      ..sort((a, b) => (b.progress ?? 0).compareTo(a.progress ?? 0));
    return active.isEmpty ? null : active.first;
  }

  MyLearningState copyWith({
    MyLearningStatus? status,
    List<EnrollmentModel>? enrollments,
    LearningFilter? filter,
    Failure? failure,
  }) {
    return MyLearningState(
      status: status ?? this.status,
      enrollments: enrollments ?? this.enrollments,
      filter: filter ?? this.filter,
      failure: failure ?? this.failure,
    );
  }
}
