import '../../../core/index.dart';
import '../../auth/cubit/index.dart';
import '../../learning/models/index.dart';
import '../../learning/services/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'course_detail_state.dart';

/// Drives the course detail screen: `GET /courses/:id/preview` (which carries
/// the curriculum and the caller's `myEnrollmentStatus`) alongside
/// `GET /courses/:id/related` for "Students also bought".
///
/// Purchase state leads with `myEnrollmentStatus` — it works for guests too
/// and distinguishes a gateway-pending payment from one awaiting manual
/// review — and is corroborated, for signed-in students only, by
/// `GET /enrollments/course/:id`. The second call exists because the first
/// field has been observed to under-report: the course page said "not
/// enrolled" while `POST /enrollments/intent` answered `409 Already enrolled`,
/// leaving the student with a button that could only fail.
class CourseDetailCubit extends AppCubit<CourseDetailState> {
  CourseDetailCubit(this._service, this._authCubit, this._learningService)
    : super(const CourseDetailState());

  final HomeService _service;
  final AuthCubit _authCubit;
  final LearningService _learningService;
  int? _courseId;

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const CourseDetailState(status: CourseDetailStatus.loading));

    final loggedIn = _authCubit.state.isAuthenticated;
    // Related courses, modules, bundles and the enrollment check load in
    // parallel — a failure in any just hides that section (or, for the
    // enrollment, falls back to the preview's own word) rather than failing
    // the whole screen.
    final detailFuture = _service.fetchCourseDetail(courseId);
    final relatedFuture = _service.fetchRelatedCourses(courseId);
    final modulesFuture = _service.fetchCourseModules(courseId);
    final bundlesFuture = _service.fetchCourseBundles(courseId);
    // Guests have no enrollment to look up and the endpoint would 401 — the
    // preview already answers for them.
    final enrollmentFuture = loggedIn
        ? _learningService.fetchCourseEnrollment(courseId)
        : Future<Result<EnrollmentModel?>>.value(
            const Result<EnrollmentModel?>.success(null),
          );

    final result = await detailFuture;
    final relatedResult = await relatedFuture;
    final modulesResult = await modulesFuture;
    final bundlesResult = await bundlesFuture;
    final enrollmentResult = await enrollmentFuture;
    if (isClosed) return;

    if (result.isFailure) {
      safeEmit(
        CourseDetailState(
          status: CourseDetailStatus.failure,
          failure: (result as ResultFailure<CourseModel>).failure,
        ),
      );
      return;
    }

    safeEmit(
      CourseDetailState(
        status: CourseDetailStatus.success,
        course: result.dataOrNull,
        isLoggedIn: loggedIn,
        enrollment: enrollmentResult.dataOrNull,
        // Recommending a course nobody can buy is worse than recommending
        // nothing — the strip hides itself when this empties out.
        relatedCourses: (relatedResult.dataOrNull ?? const []).browsable,
        modules: modulesResult.dataOrNull ?? const [],
        bundles: bundlesResult.dataOrNull ?? const [],
      ),
    );
  }

  /// Records the student's response to a promo `offer` module and flips that
  /// module's `hasResponded` locally, so the banner's button settles into its
  /// done state without a full reload. Returns the failure, or null on success.
  Future<Failure?> respondToOffer(int moduleId, {String? choiceId}) async {
    final courseId = _courseId;
    if (courseId == null) return null;
    final result = await _service.respondToOffer(
      choiceId: choiceId,
      courseId: courseId,
      moduleId: moduleId,
    );
    if (isClosed) return null;
    return result.when(
      success: (_) {
        safeEmit(
          state.copyWith(
            modules: [
              for (final m in state.modules)
                if (m.id == moduleId) m.copyWith(hasResponded: true) else m,
            ],
          ),
        );
        return null;
      },
      failure: (failure) => failure,
    );
  }

  Future<void> retry() async {
    final courseId = _courseId;
    if (courseId != null) await load(courseId);
  }
}
