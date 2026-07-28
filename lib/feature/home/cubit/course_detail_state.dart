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
  });

  final CourseDetailStatus status;
  final CourseModel? course;
  final Failure? failure;

  /// Whether a real account is signed in (guests are not).
  final bool isLoggedIn;

  /// "Students also bought", from `GET /courses/:id/related`.
  final List<CourseModel> relatedCourses;

  /// The curriculum, from `GET /courses/:id/modules` — a flat list grouped into
  /// bundles for display.
  final List<CourseModuleModel> modules;

  /// [modules] grouped by `bundleId`, bundles ordered by their first module's
  /// `order`, and modules within a bundle ordered by `order`. Modules with no
  /// bundle are grouped under a `null` key.
  List<ModuleBundle> get moduleBundles {
    if (modules.isEmpty) return const [];
    final byBundle = <int?, List<CourseModuleModel>>{};
    for (final m in modules) {
      byBundle.putIfAbsent(m.bundleId, () => []).add(m);
    }
    final bundles = byBundle.entries.map((e) {
      final items = [...e.value]
        ..sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));
      return ModuleBundle(bundleId: e.key, modules: items);
    }).toList();
    bundles.sort(
      (a, b) =>
          (a.modules.first.order ?? 0).compareTo(b.modules.first.order ?? 0),
    );
    return bundles;
  }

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
