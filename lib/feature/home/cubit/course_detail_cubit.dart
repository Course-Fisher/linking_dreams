import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'course_detail_state.dart';

/// Drives the course detail screen: `GET /courses/:id`.
class CourseDetailCubit extends AppCubit<CourseDetailState> {
  CourseDetailCubit(this._service) : super(const CourseDetailState());

  final HomeService _service;
  int? _courseId;

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const CourseDetailState(status: CourseDetailStatus.loading));
    final result = await _service.fetchCourseDetail(courseId);
    safeEmit(
      result.when(
        success: (course) => CourseDetailState(
          status: CourseDetailStatus.success,
          course: course,
        ),
        failure: (failure) => CourseDetailState(
          status: CourseDetailStatus.failure,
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
