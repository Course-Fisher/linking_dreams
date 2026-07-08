import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'my_learning_state.dart';

/// Drives the My Learning screen: `GET /enrollments/history`, with a
/// client-side filter across All / In progress / Completed.
class MyLearningCubit extends AppCubit<MyLearningState> {
  MyLearningCubit(this._service) : super(const MyLearningState());

  final LearningService _service;

  Future<void> load() async {
    emit(state.copyWith(status: MyLearningStatus.loading));
    final result = await _service.fetchMyLearning();
    safeEmit(
      result.when(
        success: (enrollments) => state.copyWith(
          status: MyLearningStatus.success,
          enrollments: enrollments,
        ),
        failure: (failure) => state.copyWith(
          status: MyLearningStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  void setFilter(LearningFilter filter) =>
      safeEmit(state.copyWith(filter: filter));
}
