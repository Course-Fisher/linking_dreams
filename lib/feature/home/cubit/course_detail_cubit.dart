import '../../../core/index.dart';
import '../../auth/cubit/index.dart';
import '../../wallet/models/index.dart';
import '../../wallet/services/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'course_detail_state.dart';

/// Drives the course detail screen: `GET /courses/:id/preview` (which carries
/// the curriculum and the caller's `myEnrollmentStatus`) alongside
/// `GET /courses/:id/related` for "Students also bought".
///
/// Purchase state comes entirely from `myEnrollmentStatus` — it works for
/// guests too and distinguishes a gateway-pending payment from one awaiting
/// manual review, so no separate enrollment lookup is needed.
class CourseDetailCubit extends AppCubit<CourseDetailState> {
  CourseDetailCubit(this._service, this._authCubit, this._paymentService)
    : super(const CourseDetailState());

  final HomeService _service;
  final AuthCubit _authCubit;
  final PaymentService _paymentService;
  int? _courseId;

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const CourseDetailState(status: CourseDetailStatus.loading));

    final loggedIn = _authCubit.state.isAuthenticated;
    // Related courses, modules, and bundles load in parallel — a failure in any
    // just hides that section rather than failing the whole screen.
    final detailFuture = _service.fetchCourseDetail(courseId);
    final relatedFuture = _service.fetchRelatedCourses(courseId);
    final modulesFuture = _service.fetchCourseModules(courseId);
    final bundlesFuture = _service.fetchCourseBundles(courseId);
    final txFuture = loggedIn ? _paymentService.fetchMyTransactions() : null;

    final result = await detailFuture;
    final relatedResult = await relatedFuture;
    final modulesResult = await modulesFuture;
    final bundlesResult = await bundlesFuture;
    final txResult = txFuture != null ? await txFuture : null;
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

    final transactions = txResult?.dataOrNull ?? <PaymentTransactionModel>[];
    final txList = transactions
        .where((t) => t.courseId == courseId)
        .toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    final match = txList.isNotEmpty ? txList.first : null;

    safeEmit(
      CourseDetailState(
        status: CourseDetailStatus.success,
        course: result.dataOrNull,
        isLoggedIn: loggedIn,
        relatedCourses: relatedResult.dataOrNull ?? const [],
        modules: modulesResult.dataOrNull ?? const [],
        bundles: bundlesResult.dataOrNull ?? const [],
        pendingTransaction: match,
      ),
    );
  }

  /// Records the student's response to a promo `offer` module and flips that
  /// module's `hasResponded` locally, so the banner's button settles into its
  /// done state without a full reload. Returns the failure, or null on success.
  Future<Failure?> respondToOffer(int moduleId) async {
    final courseId = _courseId;
    if (courseId == null) return null;
    final result = await _service.respondToOffer(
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
