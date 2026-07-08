import '../../../core/index.dart';
import '../../auth/cubit/index.dart';
import '../../learning/models/index.dart';
import '../../learning/services/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'course_detail_state.dart';

/// Drives the course detail screen: `GET /courses/:id`, plus — for signed-in
/// users — the caller's enrollment for the course. The enrollment decides
/// whether the "Explore" (reviews/announcements/resources) section unlocks,
/// while the login state decides whether course content is accessible.
class CourseDetailCubit extends AppCubit<CourseDetailState> {
  CourseDetailCubit(this._service, this._learningService, this._authCubit)
    : super(const CourseDetailState());

  final HomeService _service;
  final LearningService _learningService;
  final AuthCubit _authCubit;
  int? _courseId;

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const CourseDetailState(status: CourseDetailStatus.loading));

    final loggedIn = _authCubit.state.isAuthenticated;
    final result = await _service.fetchCourseDetail(courseId);

    if (result.isFailure) {
      safeEmit(
        CourseDetailState(
          status: CourseDetailStatus.failure,
          failure: (result as ResultFailure<CourseModel>).failure,
        ),
      );
      return;
    }

    // Only signed-in users have an enrollment to look up.
    EnrollmentModel? enrollment;
    if (loggedIn) {
      final enrollResult = await _learningService.fetchCourseEnrollment(
        courseId,
      );
      enrollment = enrollResult.dataOrNull;
    }

    safeEmit(
      CourseDetailState(
        status: CourseDetailStatus.success,
        course: result.dataOrNull,
        isLoggedIn: loggedIn,
        enrollment: enrollment,
      ),
    );
  }

  Future<void> retry() async {
    final courseId = _courseId;
    if (courseId != null) await load(courseId);
  }
}
