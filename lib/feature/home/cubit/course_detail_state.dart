part of 'course_detail_cubit.dart';

enum CourseDetailStatus { loading, success, failure }

class CourseDetailState {
  const CourseDetailState({
    this.status = CourseDetailStatus.loading,
    this.course,
    this.failure,
    this.isLoggedIn = false,
    this.relatedCourses = const [],
    this.modules = const [],
    this.bundles = const [],
    this.pendingTransaction,
  });

  final CourseDetailStatus status;
  final CourseModel? course;
  final Failure? failure;

  /// Whether a real account is signed in (guests are not).
  final bool isLoggedIn;

  /// "Students also bought", from `GET /courses/:id/related`.
  final List<CourseModel> relatedCourses;

  /// The curriculum, from `GET /courses/:id/modules` — a flat list in display
  /// order (day content interleaved with the occasional promo "offer" card).
  final List<CourseModuleModel> modules;

  /// Installment bundles for this course, from `GET /courses/:id/modules/bundles`.
  final List<CourseBundleModel> bundles;

  /// The student's own most-recent transaction for this course — populated only
  /// when [isPaymentPending] or [isPendingVerification] so the course detail
  /// can show the bill/proof images in-place without a separate screen.
  final PaymentTransactionModel? pendingTransaction;

  CourseDetailState copyWith({
    CourseDetailStatus? status,
    CourseModel? course,
    Failure? failure,
    bool? isLoggedIn,
    List<CourseModel>? relatedCourses,
    List<CourseModuleModel>? modules,
    List<CourseBundleModel>? bundles,
    PaymentTransactionModel? pendingTransaction,
    bool clearPendingTransaction = false,
  }) {
    return CourseDetailState(
      status: status ?? this.status,
      course: course ?? this.course,
      failure: failure ?? this.failure,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      relatedCourses: relatedCourses ?? this.relatedCourses,
      modules: modules ?? this.modules,
      bundles: bundles ?? this.bundles,
      pendingTransaction: clearPendingTransaction
          ? null
          : pendingTransaction ?? this.pendingTransaction,
    );
  }

  /// The actual day-by-day content, in API order — one tab per entry.
  List<CourseModuleModel> get dayModules =>
      modules.where((m) => !m.isOffer).toList();

  /// Promo/info cards (`type: "offer"`) — shown as banners, not day tabs.
  List<CourseModuleModel> get offerModules =>
      modules.where((m) => m.isOffer).toList();

  /// Course content (sections/lessons) is accessible once signed in.
  bool get contentUnlocked => isLoggedIn;

  /// The "Explore" extras unlock once the student owns the course.
  ///
  /// The preview endpoint's `myEnrollmentStatus` is the sole source of truth.
  bool get hasPurchased => course?.myEnrollmentStatus.isActive ?? false;

  /// An order exists but the gateway hasn't confirmed it yet — the CTA shows
  /// "Payment processing" instead of offering to enroll again.
  bool get isPaymentPending =>
      !hasPurchased && (course?.myEnrollmentStatus.isPaymentPending ?? false);

  /// A manual/QR payment proof was submitted and is awaiting admin review —
  /// the CTA shows "Payment under review" and can't be re-triggered (there's
  /// no gateway to poll; only an admin resolves it).
  bool get isPendingVerification =>
      !hasPurchased &&
      (course?.myEnrollmentStatus.isPendingVerification ?? false);
}
