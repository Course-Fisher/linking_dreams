part of 'course_detail_cubit.dart';

enum CourseDetailStatus { loading, success, failure }

class CourseDetailState {
  const CourseDetailState({
    this.status = CourseDetailStatus.loading,
    this.course,
    this.failure,
    this.isLoggedIn = false,
    this.enrollment,
    this.relatedCourses = const [],
    this.modules = const [],
    this.bundles = const [],
  });

  final CourseDetailStatus status;
  final CourseModel? course;
  final Failure? failure;

  /// Whether a real account is signed in (guests are not).
  final bool isLoggedIn;

  /// The caller's enrollment for this course, from
  /// `GET /enrollments/course/:id` — null for guests, for the un-enrolled, and
  /// whenever that call didn't answer. A corroborating second source for
  /// [hasPurchased], never the primary one.
  final EnrollmentModel? enrollment;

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
    EnrollmentModel? enrollment,
    List<CourseModel>? relatedCourses,
    List<CourseModuleModel>? modules,
    List<CourseBundleModel>? bundles,
  }) {
    return CourseDetailState(
      status: status ?? this.status,
      course: course ?? this.course,
      failure: failure ?? this.failure,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      enrollment: enrollment ?? this.enrollment,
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
  /// The preview's `myEnrollmentStatus` answers first and answers for guests,
  /// but it is **not** the sole source of truth: it is a single word from a
  /// vocabulary the backend can extend, and when this app doesn't recognise
  /// the word the result is the one wrong answer that looks normal — a
  /// "Enroll" button that the server then rejects with `409 Already enrolled`.
  /// [enrollment] is the second opinion `docs/payment_api.md` points at.
  ///
  /// The fallback keeps the old rule — only a `full`/`partial` enrollment is
  /// ownership, since a free-tier row on a paid course still has an upgrade to
  /// sell — with one addition: on a **wholly free** course there is nothing
  /// left to buy, so any live enrollment is full ownership whatever
  /// `accessType` the backend stamped on it.
  bool get hasPurchased {
    final status = course?.myEnrollmentStatus;
    if (status?.isEnrolled ?? false) return true;
    // Refunded or cancelled is the server's own word that the student is out
    // — a local enrollment row that hasn't caught up must not override it.
    if (status?.isEnded ?? false) return false;
    final e = enrollment;
    // The row's own `status`, not `isCompleted` — that getter also fires on
    // 100% progress, which a `refunded` enrollment can still carry.
    if (e == null ||
        !(e.status == EnrollmentStatus.active ||
            e.status == EnrollmentStatus.completed)) {
      return false;
    }
    if (course?.isFree ?? false) return true;
    return e.accessType == AccessType.full ||
        e.accessType == AccessType.partial;
  }

  /// Enrolled on the free trial alone: `freeTrial.used` with a paid
  /// installment still to buy. The bar offers "Go to course" plus the
  /// installments, never "Start free trial" again.
  bool get isOnFreeTrial =>
      hasPurchased &&
      (course?.freeTrial?.used ?? false) &&
      bundles.any((b) => !b.isFreeTrial && !b.isOwned);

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

  /// Why someone on the outside can't enroll right now, or null when they can.
  ///
  /// **Never non-null for an insider.** A student who owns the course, or has
  /// a payment in flight, keeps their own CTA — none of these reasons affect
  /// the people already through the door, and a finished cohort or a full room
  /// doesn't revoke anyone's access.
  ///
  /// Ordered by whose decision it is. The admin pulling the course
  /// ([CourseModel.isHiddenFromApp]) outranks everything; then a full room,
  /// which is the more specific and more actionable thing to say than the
  /// generic "closed"; then the cohort having started.
  CourseUnavailableReason? get unavailableReason {
    final course = this.course;
    if (course == null) return null;
    if (hasPurchased || isPaymentPending || isPendingVerification) return null;
    if (course.isHiddenFromApp) return CourseUnavailableReason.withdrawn;
    if (course.isSoldOut) return CourseUnavailableReason.soldOut;
    if (!course.enrollmentOpen) return CourseUnavailableReason.enrollmentClosed;
    return null;
  }

  /// Anything at all stopping an outsider from enrolling.
  bool get canEnroll => unavailableReason == null;

  /// The cohort has started and the backend takes no more students
  /// (`enrollmentOpen: false`) — "too late", not "sold out".
  bool get isEnrollmentClosed =>
      unavailableReason == CourseUnavailableReason.enrollmentClosed;

  /// Every seat is taken. Distinct from [isEnrollmentClosed]: this one can
  /// change back if someone drops, and it is the reason the course is also
  /// gone from every rail and search result.
  bool get isSoldOut => unavailableReason == CourseUnavailableReason.soldOut;
}

/// Why a course can't be enrolled in. See
/// [CourseDetailState.unavailableReason].
enum CourseUnavailableReason {
  /// The admin pulled the course from the app (`isHiddenFromApp`). Reachable
  /// only by someone who already had the link — it is filtered out of every
  /// list the app draws.
  withdrawn,

  /// `seatsLeft` has run out against a configured `totalSeats`.
  soldOut,

  /// The cohort has already started (`enrollmentOpen: false`).
  enrollmentClosed;

  /// The short word for the sticky bar, where the price would otherwise be.
  String get barValue => switch (this) {
    CourseUnavailableReason.withdrawn => 'Unavailable',
    CourseUnavailableReason.soldOut => 'Sold out',
    CourseUnavailableReason.enrollmentClosed => 'Closed',
  };

  /// What the muted button reads.
  String get ctaLabel => switch (this) {
    CourseUnavailableReason.withdrawn => 'Not available',
    CourseUnavailableReason.soldOut => 'Sold out',
    CourseUnavailableReason.enrollmentClosed => 'Enrollment closed',
  };

  /// The snackbar shown when someone taps the muted button — the only thing
  /// that explains why it is inert, which is why the button is muted rather
  /// than disabled (a disabled button swallows the tap).
  String get explanation => switch (this) {
    CourseUnavailableReason.withdrawn =>
      'This course is no longer available in the app. '
          'Please contact us if you were expecting to join it.',
    CourseUnavailableReason.soldOut =>
      'This course is full — every seat has been taken. '
          'Watch for the next batch.',
    CourseUnavailableReason.enrollmentClosed =>
      'Enrollment for this course is closed — it has already started. '
          'Watch for the next batch.',
  };
}
