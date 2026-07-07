import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'home_state.dart';

/// Orchestrates the Home dashboard: asks the [HomeService] for data and maps the
/// resulting [Result] onto view state. Holds no Flutter/UI dependencies.
class HomeCubit extends AppCubit<HomeState> {
  HomeCubit(this._service) : super(const HomeState());

  final HomeService _service;

  Future<void> loadDashboard() async {
    emit(state.copyWith(status: HomeStatus.loading));

    final result = await _service.fetchDashboard();

    safeEmit(
      result.when(
        success: (data) => HomeState(status: HomeStatus.success, data: data),
        failure: (f) => HomeState(status: HomeStatus.failure, failure: f),
      ),
    );
  }
}
