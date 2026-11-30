part of 'learn_cubit.dart';

enum LearnStatus { loading, success, failure }

/// Which content universe the player is showing.
enum LearnMode { liveClasses, courseContent }

class LearnState {
  const LearnState({
    this.status = LearnStatus.loading,
    this.failure,
    this.courseId,
    this.courseTitle = '',
    this.modules = const [],
    this.bundles = const [],
    this.sections = const [],
    this.progress,
    this.submissionsByAssignmentId = const {},
    this.mode = LearnMode.liveClasses,
    this.selectedModuleId,
    this.selectedSectionId,
    this.selectedLessonId,
    this.focusTab,
    this.focusItemId,
  });

  final LearnStatus status;
  final Failure? failure;

  /// The course being played. Carried on the state (not just the cubit) so the
  /// checkout sheet opened from a locked class knows what it's buying into.
  final int? courseId;
  final String courseTitle;

  /// The whole `/modules` feed in API order — cohort classes plus any slot
  /// cards (offer / payment / notification / ad), which keep their position
  /// and get their own tab.
  final List<CourseModuleModel> modules;

  /// The course's installment bundles, from `GET /courses/:id/modules/bundles`
  /// — the purchase options behind a locked class, each already knowing
  /// whether this student owns it.
  final List<CourseBundleModel> bundles;

  /// The bundle that would unlock [moduleId], or null when the backend sent no
  /// bundle covering it — in which case the class has no price to advertise
  /// and the hero keeps its plain lock notice.
  CourseBundleModel? bundleFor(int moduleId) {
    for (final b in bundles) {
      if (b.covers(moduleId)) return b;
    }
    return null;
  }

  /// Whether a locked class can actually be bought out of right now: there's a
  /// bundle covering it and the student doesn't already own that bundle. (An
  /// owned bundle over a still-locked module means the backend hasn't caught
  /// up — selling it twice is the one thing not to do.) A bundle whose
  /// payment is already in review isn't for sale either.
  bool canUnlock(int moduleId) {
    final bundle = bundleFor(moduleId);
    return bundle != null && !bundle.isOwned && !bundle.isInReview;
  }

  /// The student's open payment covering [moduleId], when its proof is in and
  /// an admin is reviewing it — the hero says so instead of asking for money
  /// twice. Read off the bundle rows (`pendingPayment` is on each).
  PendingPaymentModel? paymentInReviewFor(int moduleId) {
    final bundle = bundleFor(moduleId);
    final pending = bundle?.pendingPayment;
    return pending != null && pending.isInReview ? pending : null;
  }

  /// The payment-slot card's own open order, when its proof is in review: the
  /// next installment's `pendingPayment`.
  PendingPaymentModel? get nextPaymentInReview {
    for (final bundle in bundles) {
      if (bundle.isOwned) continue;
      final pending = bundle.pendingPayment;
      if (pending != null && pending.isInReview) return pending;
    }
    return null;
  }

  /// The next installment still for sale — lowest `order` among the ones this
  /// student doesn't own (and isn't waiting on an admin for). What a `payment` card is asking them to buy: it
  /// names no price of its own, so the course's own purchase ladder is the
  /// only place one can come from. Null once everything is paid for.
  CourseBundleModel? get nextPayableBundle {
    CourseBundleModel? next;
    for (final bundle in bundles) {
      if (bundle.isOwned || bundle.isInReview) continue;
      if (next == null || bundle.order < next.order) next = bundle;
    }
    return next;
  }

  /// Whether any actual class is still shut. Lets a paid-up payment card tell
  /// the difference between "you're done here" and "access hasn't landed yet".
  bool get hasLockedClasses => modules.any((m) => !m.isSlot && m.isLocked);

  /// Just the classes — slot cards excluded. Used for counts, not for tabs.
  List<CourseModuleModel> get dayModules =>
      modules.where((m) => !m.isSlot).toList();

  /// What the "Your progress" strip should state.
  ///
  /// `GET /courses/:id/progress` is the source, **corrected upwards** against
  /// the classes already on screen. The endpoint has been seen answering
  /// `0 of 0` for a cohort with five classes already marked `completed` in the
  /// very same `/modules` feed — and a strip that reads "0 of 11" under a day
  /// strip showing five finished classes is worse than no strip at all.
  ///
  /// Only ever corrects *upwards*, so a backend that tracks something richer
  /// than the app can see (attendance, partial credit) always wins. The
  /// percentage follows the same rule: derived from the corrected counts, or
  /// the server's own figure when that is higher.
  ///
  /// **This is a display repair, not progress tracking.** `ModuleStatus
  /// .completed` is the *class's* lifecycle — the session has happened — not a
  /// per-student completion mark, and the app has no way to set one: every
  /// progress endpoint it knows is a `GET`. Per-student completion has to come
  /// from the backend, which already has `/courses/:id/attendance/me` to build
  /// it from.
  CourseProgressModel? get displayProgress {
    final reported = progress;
    final classes = dayModules;
    if (reported == null && classes.isEmpty) return null;

    final total = _largest(reported?.totalModules, classes.length);
    if (total == 0) return null;
    final held = classes.where((m) => m.isCompleted).length;
    final completed = _largest(
      reported?.completedModules,
      held,
    ).clamp(0, total);
    final derivedPercent = completed / total * 100;
    final percent = _largestNum(reported?.progressPercent, derivedPercent);
    return CourseProgressModel(
      courseId: reported?.courseId ?? courseId,
      totalModules: total,
      completedModules: completed,
      progressPercent: percent,
    );
  }

  static int _largest(int? a, int b) => (a ?? 0) > b ? a! : b;

  static num _largestNum(num? a, num b) => (a ?? 0) > b ? a! : b;

  /// Whether the tab currently open is a slot card rather than a class.
  bool get isSlotSelected => selectedModule?.isSlot ?? false;

  /// The selected tab's label ("D3", "Offer") — same numbering the tab bar
  /// shows, so the hero card and the tab always agree.
  String? get selectedDayLabel {
    final i = modules.indexWhere((m) => m.id == selectedModuleId);
    return i < 0 ? null : moduleTabLabels(modules)[i];
  }

  /// Course Content: sections → lessons.
  final List<CourseSectionSummary> sections;
  final CourseProgressModel? progress;
  final Map<int, AssignmentSubmissionModel> submissionsByAssignmentId;

  final LearnMode mode;
  final int? selectedModuleId;
  final int? selectedSectionId;
  final int? selectedLessonId;

  /// The class tab a notification deep link asked for (`notes`, `resources`,
  /// `assignments`, `announcements`), opened on arrival. Null opens Notes.
  final String? focusTab;

  /// The note / resource / assignment / announcement a deep link points at,
  /// scrolled to and highlighted inside [focusTab].
  final int? focusItemId;

  /// [focusTab] as an index into the class tabs.
  int get focusTabIndex => switch (focusTab) {
    'resources' => 1,
    'assignments' => 2,
    'announcements' => 3,
    _ => 0,
  };

  /// What the day strip shows: the whole feed, in the server's order. Every
  /// non-class item — a notice (`type: "notification"`) included — is a row of
  /// its own at its `order` position between the classes, never drawn inside
  /// a class. Day numbering is unaffected: [moduleTabLabels] counts only
  /// non-slot modules, so a notice between D7 and D8 never renumbers a D-chip.
  List<CourseModuleModel> get dayStripModules => modules;

  bool get hasModules => modules.isNotEmpty;
  bool get hasCurriculum => sections.isNotEmpty;

  /// Course Content mode is disabled for now — Live Classes only. Restore
  /// this (`hasModules && hasCurriculum`) when Course Content is needed again.
  bool get showModeToggle => false;

  CourseModuleModel? get selectedModule {
    for (final m in modules) {
      if (m.id == selectedModuleId) return m;
    }
    return null;
  }

  CourseSectionSummary? get selectedSection {
    for (final s in sections) {
      if (s.id == selectedSectionId) return s;
    }
    return null;
  }

  CourseLessonSummary? get selectedLesson {
    for (final s in sections) {
      for (final l in s.lessons) {
        if (l.id == selectedLessonId) return l;
      }
    }
    return null;
  }

  /// The video to play for the current mode's selection, or null when there's
  /// nothing playable (locked, scheduled-with-no-recording, empty).
  String? get selectedVideoUrl {
    if (mode == LearnMode.liveClasses) {
      final m = selectedModule;
      if (m == null) return null;
      return m.hasRecording ? m.recordedClassUrl : null;
    }
    // Curriculum strips `videoUrl` server-side when the lesson is locked.
    return selectedLesson?.videoUrl;
  }

  AssignmentSubmissionModel? submissionFor(int assignmentId) =>
      submissionsByAssignmentId[assignmentId];

  LearnState copyWith({
    LearnStatus? status,
    Failure? failure,
    int? courseId,
    String? courseTitle,
    List<CourseModuleModel>? modules,
    List<CourseBundleModel>? bundles,
    List<CourseSectionSummary>? sections,
    CourseProgressModel? progress,
    Map<int, AssignmentSubmissionModel>? submissionsByAssignmentId,
    LearnMode? mode,
    int? selectedModuleId,
    int? selectedSectionId,
    int? selectedLessonId,
    String? focusTab,
    int? focusItemId,
    bool clearFocus = false,
  }) {
    return LearnState(
      status: status ?? this.status,
      failure: failure ?? this.failure,
      courseId: courseId ?? this.courseId,
      courseTitle: courseTitle ?? this.courseTitle,
      modules: modules ?? this.modules,
      bundles: bundles ?? this.bundles,
      sections: sections ?? this.sections,
      progress: progress ?? this.progress,
      submissionsByAssignmentId:
          submissionsByAssignmentId ?? this.submissionsByAssignmentId,
      mode: mode ?? this.mode,
      selectedModuleId: selectedModuleId ?? this.selectedModuleId,
      selectedSectionId: selectedSectionId ?? this.selectedSectionId,
      selectedLessonId: selectedLessonId ?? this.selectedLessonId,
      focusTab: clearFocus ? null : (focusTab ?? this.focusTab),
      focusItemId: clearFocus ? null : (focusItemId ?? this.focusItemId),
    );
  }
}
