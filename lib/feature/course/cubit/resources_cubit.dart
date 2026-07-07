import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'resources_state.dart';

/// Drives the resources screen: `GET /courses/:id/resources` (enrolled
/// students only — expect a 401/403-mapped [Failure] until auth is wired up).
class ResourcesCubit extends AppCubit<ResourcesState> {
  ResourcesCubit(this._service) : super(const ResourcesState());

  final CourseService _service;
  int? _courseId;

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const ResourcesState(status: ResourcesStatus.loading));
    final result = await _service.fetchResources(courseId);
    safeEmit(
      result.when(
        success: (resources) => ResourcesState(
          status: ResourcesStatus.success,
          resources: resources,
        ),
        failure: (failure) => ResourcesState(
          status: ResourcesStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> retry() async {
    final courseId = _courseId;
    if (courseId != null) await load(courseId);
  }
}
