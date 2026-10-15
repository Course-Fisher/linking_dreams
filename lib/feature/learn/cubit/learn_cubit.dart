import 'dart:io';

import '../../../core/index.dart';
import '../../home/models/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'learn_state.dart';

/// Drives the course-player ("learn") screen. On [load] it fetches the modules
/// (Live Classes), the curriculum (Course Content), the course progress and the
/// student's assignment submissions in parallel — a failure in any one is
/// non-fatal as long as there's *something* to show. Holds the current mode and
/// selected item, and owns assignment submission.
class LearnCubit extends AppCubit<LearnState> {
  LearnCubit(this._service) : super(const LearnState());

  final LearnService _service;
  int? _courseId;

  /// Loads the course player. [initialModuleId] opens a specific live class —
  /// it comes from a notification deep link and is honoured only when the
  /// course actually contains that module.
  Future<void> load(
    int courseId, {
    String courseTitle = '',
    int? initialModuleId,
  }) async {
    _courseId = courseId;
    emit(
      LearnState(
        status: LearnStatus.loading,
        courseId: courseId,
        courseTitle: courseTitle,
      ),
    );

    final modulesFuture = _service.fetchModules(courseId);
    final curriculumFuture = _service.fetchCurriculum(courseId);
    final progressFuture = _service.fetchCourseProgress(courseId);
    final submissionsFuture = _service.fetchMyAssignmentSubmissions(courseId);
    final bundlesFuture = _service.fetchCourseBundles(courseId);

    final modulesResult = await modulesFuture;
    final curriculumResult = await curriculumFuture;
    final progressResult = await progressFuture;
    final submissionsResult = await submissionsFuture;
    final bundlesResult = await bundlesFuture;
    if (isClosed) return;

    // Slot cards (offer / payment / notification / ad) ride along in the same
    // feed and keep their position — each gets its own tab.
    // `_firstPlayableModule` skips them so the screen never opens on an ad.
    final modules = [...?modulesResult.dataOrNull];
    // `/modules` no longer sends `order`; it arrives in display order. Only
    // sort when the field is actually present, since sorting on an all-zero
    // key would shuffle the list (List.sort isn't stable).
    if (modules.any((m) => m.order != null)) {
      modules.sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));
    }
    final sections =
        curriculumResult.dataOrNull ?? const <CourseSectionSummary>[];

    // Nothing to show at all → surface the modules failure.
    if (modules.isEmpty && sections.isEmpty) {
      safeEmit(
        LearnState(
          status: LearnStatus.failure,
          courseId: courseId,
          courseTitle: courseTitle,
          failure: modulesResult is ResultFailure<List<CourseModuleModel>>
              ? modulesResult.failure
              : (curriculumResult as ResultFailure<List<CourseSectionSummary>>?)
                    ?.failure,
        ),
      );
      return;
    }

    // A deep-linked module wins over the auto-pick, but only if it's really in
    // this course — a stale or cross-course link falls back to the first
    // playable class rather than opening on nothing.
    // Otherwise open on the day the student is actually on — a student coming
    // back on day 8 wants day 8, not day 1. The server names that class
    // (`isCurrent`); a feed without one (every class done, or an older
    // payload) keeps the local guess, and only falls back to the first
    // playable class when no day carries a date to place it by.
    final deepLinked = _moduleById(modules, initialModuleId);
    final firstModule =
        deepLinked ??
        _currentModule(modules) ??
        _dayToOpen(modules) ??
        _firstPlayableModule(modules);
    final (firstSectionId, firstLessonId) = _firstLesson(sections);

    safeEmit(
      LearnState(
        status: LearnStatus.success,
        courseId: courseId,
        courseTitle: courseTitle,
        modules: modules,
        // Non-fatal like every other side load: no bundles just means a locked
        // class shows its lock notice without a price beside it.
        bundles: bundlesResult.dataOrNull ?? const [],
        sections: sections,
        progress: progressResult.dataOrNull,
        submissionsByAssignmentId: {
          for (final s in submissionsResult.dataOrNull ?? const [])
            s.assignmentId: s,
        },
        // Course Content mode is disabled for now — Live Classes only.
        // Restore this when Course Content is needed again:
        // mode: modules.isNotEmpty
        //     ? LearnMode.liveClasses
        //     : LearnMode.courseContent,
        mode: LearnMode.liveClasses,
        selectedModuleId: firstModule?.id,
        selectedSectionId: firstSectionId,
        selectedLessonId: firstLessonId,
      ),
    );

    if (firstModule != null) {
      _fetchModuleDetail(firstModule.id);
    }
  }

  /// The deep-linked module, when [id] is set and names a real class in this
  /// course. Slot cards are excluded so a stale link can't open on an ad.
  CourseModuleModel? _moduleById(List<CourseModuleModel> all, int? id) {
    if (id == null) return null;
    for (final m in all) {
      if (m.id == id && !m.isSlot) return m;
    }
    return null;
  }

  /// The class the server marks `isCurrent`: live now, else the first one not
  /// completed or cancelled. Null once every class is done.
  CourseModuleModel? _currentModule(List<CourseModuleModel> all) {
    for (final m in all) {
      if (m.isCurrent && !m.isSlot) return m;
    }
    return null;
  }

  /// The day to open on, in the order a student would look for it: the class
  /// that's live right now, the one dated today, the next one due to start,
  /// and — for a cohort that has already wrapped — the most recent class,
  /// which is where they left off.
  ///
  /// "Today" is [CourseModuleModel.isToday], which reads the date when the
  /// class carries one and only falls back to `status` when it doesn't: the
  /// backend marks a class `completed` the moment it ends, so by the afternoon
  /// today's class no longer reads as scheduled.
  ///
  /// Locked days are skipped for the same reason the tab strip won't promote
  /// them — opening straight onto a paywall isn't where a student's day
  /// starts, so they land on something they can actually watch instead.
  CourseModuleModel? _dayToOpen(List<CourseModuleModel> all) {
    final open = all.where((m) => !m.isSlot && m.isUnlocked).toList();

    for (final m in open) {
      if (m.isLive) return m;
    }
    for (final m in open) {
      if (m.isToday) return m;
    }

    final now = DateTime.now();
    final dated = open.where((m) => m.startsAt != null);

    // The next class due to start.
    CourseModuleModel? next;
    for (final m in dated) {
      final at = m.startsAt!.toLocal();
      if (at.isAfter(now) &&
          (next == null || at.isBefore(next.startsAt!.toLocal()))) {
        next = m;
      }
    }
    if (next != null) return next;

    // Nothing ahead: the cohort is over, so open on its last class.
    CourseModuleModel? latest;
    for (final m in dated) {
      if (latest == null ||
          m.startsAt!.toLocal().isAfter(latest.startsAt!.toLocal())) {
        latest = m;
      }
    }
    return latest;
  }

  /// Prefer the first unlocked class that actually has a recording, then the
  /// first unlocked one, then just the first. Slot cards are never auto-opened
  /// — they read as unlocked, so without this the screen could land on an ad.
  CourseModuleModel? _firstPlayableModule(List<CourseModuleModel> all) {
    final modules = all.where((m) => !m.isSlot).toList();
    if (modules.isEmpty) return null;
    for (final m in modules) {
      if (m.isUnlocked && m.hasRecording) return m;
    }
    for (final m in modules) {
      if (m.isUnlocked) return m;
    }
    return modules.first;
  }

  (int?, int?) _firstLesson(List<CourseSectionSummary> sections) {
    for (final s in sections) {
      if (s.lessons.isNotEmpty) return (s.id, s.lessons.first.id);
    }
    return (sections.isNotEmpty ? sections.first.id : null, null);
  }

  /// Fills in what `/courses/:id/modules` leaves out for one class — its own
  /// `joinClassUrl` and schedule, both of which differ per day and only exist
  /// on `/courses/:id/modules/:moduleId`.
  ///
  /// Runs on every pick of a day, not once per module: a class going live, its
  /// meet link being published, a recording landing — all of it happens while
  /// this screen is open, so re-selecting a day is how a student asks for the
  /// current state of it.
  ///
  /// Runs for slot cards too, not just classes: the list payload can be
  /// trimmed to a title, and the artwork, pitch and choices a card renders
  /// live on the detail response.
  ///
  /// Skipped entirely for a *locked* module of any kind. There is nothing to
  /// fetch: the single-module endpoint answers 403 rather than degrading, and
  /// the list already blanked the card's `offerData` on the way out. The hero
  /// (or the card's own lock note) says so from `title`/`description`, which
  /// stay readable while locked.
  ///
  /// Merged rather than swapped in — see [CourseModuleModel.mergeDetail] for
  /// why replacing the row outright would unlock it.
  Future<void> _fetchModuleDetail(int moduleId) async {
    final courseId = _courseId;
    if (courseId == null) return;
    final module = _moduleInState(moduleId);
    if (module == null || module.isLocked) return;

    final result = await _service.fetchModuleDetail(
      courseId: courseId,
      moduleId: moduleId,
    );
    if (isClosed) return;
    result.when(
      success: (detail) {
        safeEmit(
          state.copyWith(
            modules: [
              for (final m in state.modules)
                if (m.id == moduleId) m.mergeDetail(detail) else m,
            ],
          ),
        );
      },
      // Nothing to do on failure: the row keeps whatever the list gave it, and
      // the next pick of this day tries again.
      failure: (_) {},
    );
  }

  CourseModuleModel? _moduleInState(int moduleId) {
    for (final m in state.modules) {
      if (m.id == moduleId) return m;
    }
    return null;
  }

  void selectModule(int moduleId) {
    safeEmit(
      state.copyWith(selectedModuleId: moduleId, mode: LearnMode.liveClasses),
    );
    _fetchModuleDetail(moduleId);
  }

  void selectLesson(int sectionId, int lessonId) => safeEmit(
    state.copyWith(
      selectedSectionId: sectionId,
      selectedLessonId: lessonId,
      mode: LearnMode.courseContent,
    ),
  );

  void setMode(LearnMode mode) => safeEmit(state.copyWith(mode: mode));

  /// Submits [notes], [links] and [files] for [assignmentId]; on success folds
  /// the returned submission into the map so the tab reflects it. Returns
  /// whether it worked.
  Future<bool> submitAssignment(
    int assignmentId, {
    String notes = '',
    List<String> links = const [],
    List<File> files = const [],
  }) async {
    final result = await _service.submitAssignment(
      assignmentId,
      notes: notes,
      links: links,
      files: files,
    );
    if (isClosed) return false;
    return result.when(
      success: (submission) {
        safeEmit(
          state.copyWith(
            submissionsByAssignmentId: {
              ...state.submissionsByAssignmentId,
              submission.assignmentId: submission,
            },
          ),
        );
        return true;
      },
      failure: (_) => false,
    );
  }

  /// Records the student's response to an `offer` card — optionally naming the
  /// [choiceId] they picked — and flips its `hasResponded` locally. Returns the
  /// failure, or null on success. Only `offer` modules accept this; the other
  /// slot types are one-way.
  Future<Failure?> respondToOffer(int moduleId, {String? choiceId}) async {
    final courseId = _courseId;
    if (courseId == null) return null;
    final result = await _service.respondToOffer(
      courseId: courseId,
      moduleId: moduleId,
      choiceId: choiceId,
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
    if (courseId != null) await load(courseId, courseTitle: state.courseTitle);
  }
}
