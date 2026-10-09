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

  CourseDetailState copyWith({
    CourseDetailStatus? status,
    CourseModel? course,
    Failure? failure,
    bool? isLoggedIn,
    List<CourseModel>? relatedCourses,
    List<CourseModuleModel>? modules,
    List<CourseBundleModel>? bundles,
  }) {
    return CourseDetailState(
      status: status ?? this.status,
      course: course ?? this.course,
      failure: failure ?? this.failure,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      relatedCourses: relatedCourses ?? this.relatedCourses,
      modules: modules ?? this.modules,
      bundles: bundles ?? this.bundles,
    );
  }

  /// The actual day-by-day content, in API order — one tab per entry.
  List<CourseModuleModel> get dayModules =>
      modules.where((m) => !m.isSlot).toList();

  /// Slot cards shown as banners on the course page, rather than as day tabs.
  ///
  /// Notices are deliberately excluded. They're day-to-day messages for people
  /// already in the class ("our teacher will be absent today"), so on the
  /// public course page they're at best noise and at worst a warning to
  /// someone deciding whether to buy — and they arrive `isUnlocked: false`,
  /// which stamped "Unlocks with your enrollment" on the card even for a
  /// student who *is* enrolled. They keep their own chip in the day strip
  /// inside the course, which is where they belong.
  ///
  /// Offers are excluded too: they're a thing an enrolled student acts on from
  /// the day-wise list, and the backend only sends them to enrolled students
  /// anyway — on the course page they'd be a promo for people who can't
  /// answer it.
  List<CourseModuleModel> get promoModules => modules
      .where(
        (m) =>
            m.isSlot &&
            m.type != ModuleType.notification &&
            m.type != ModuleType.offer,
      )
      .toList();

  /// Course content (sections/lessons) is accessible once signed in.
  bool get contentUnlocked => isLoggedIn;

  /// The "Explore" extras unlock once the student owns the course.
  ///
  /// The preview endpoint's `myEnrollmentStatus` is the sole source of truth.
  bool get hasPurchased => course?.myEnrollmentStatus.isEnrolled ?? false;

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

  /// The cohort has started and the backend takes no more students
  /// (`enrollmentOpen: false`) — the CTA says so instead of opening a checkout
  /// the intent call would refuse.
  ///
  /// Only true for someone still on the outside: a student who already owns
  /// the course, or has a payment in flight, keeps their own CTA. Closing the
  /// door doesn't affect the people already through it.
  bool get isEnrollmentClosed =>
      course != null &&
      !course!.enrollmentOpen &&
      !hasPurchased &&
      !isPaymentPending &&
      !isPendingVerification;
}
