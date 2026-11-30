import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/index.dart';
import '../../home/models/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'learn_state.dart';

class LearnCubit extends AppCubit<LearnState> {
  LearnCubit(this._service) : super(const LearnState());

  final LearnService _service;
  int? _courseId;

  Future<void> load(
    int courseId, {
    String courseTitle = '',
    int? initialModuleId,
    String? initialTab,
    int? initialItemId,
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
    final modules = arrangeFeed([...?modulesResult.dataOrNull]);
    final sections =
        curriculumResult.dataOrNull ?? const <CourseSectionSummary>[];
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
    // this course — a stale or cross-course link falls back to the auto-pick
    // rather than opening on nothing.
    // Otherwise open on today's class — a student coming back on day 10 wants
    // day 10, centred in the strip, not day 1. Dated before the first emit so
    // the strip opens on the right day instead of hopping to it a beat later.
    final deepLinked = _moduleById(modules, initialModuleId);
    final dated = deepLinked == null
        ? await _dateAroundGuess(courseId, modules)
        : const <int>{};
    if (isClosed) return;
    final firstModule = deepLinked ?? _dayToOpen(modules);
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
        mode: LearnMode.liveClasses,
        selectedModuleId: firstModule?.id,
        selectedSectionId: firstSectionId,
        selectedLessonId: firstLessonId,
        // Only for the class the link named (or no class named at all — an
        // assignment target says which tab and item, not which class).
        focusTab: deepLinked != null || initialModuleId == null
            ? initialTab
            : null,
        focusItemId: deepLinked != null || initialModuleId == null
            ? initialItemId
            : null,
      ),
    );

    // Already fetched while dating the guess — asking again a millisecond later
    // can't say anything new.
    if (firstModule != null && !dated.contains(firstModule.id)) {
      _fetchModuleDetail(firstModule.id);
    }
  }

  /// The feed in the order the day strip draws it: the server's `order`,
  /// except that a notice with a day (`liveStartedAt` = midnight Nepal time of
  /// that day) sits on that day — right after the last class dated before it
  /// — rather than wherever its `order` put it. Notices without a day keep
  /// their `order` position.
  @visibleForTesting
  static List<CourseModuleModel> arrangeFeed(List<CourseModuleModel> feed) {
    final modules = [...feed];
    if (modules.any((m) => m.order != null)) {
      // `List.sort` isn't stable; the index tiebreak keeps the server's
      // relative order for equal `order`s.
      final position = {for (final (i, m) in modules.indexed) m: i};
      modules.sort((a, b) {
        final byOrder = (a.order ?? 0).compareTo(b.order ?? 0);
        return byOrder != 0 ? byOrder : position[a]!.compareTo(position[b]!);
      });
    }
    bool isDatedNotice(CourseModuleModel m) =>
        m.type == ModuleType.notification && m.liveStartedAt != null;
    final notices = modules.where(isDatedNotice).toList();
    if (notices.isEmpty) return modules;

    final arranged = modules.where((m) => !isDatedNotice(m)).toList();
    for (final notice in notices) {
      final day = NepalTime.dateOf(notice.liveStartedAt!);
      // After the last class dated before the notice's day; if every dated
      // class is on or after it, before the first of those; with no dated
      // class at all, the notice keeps its `order` slot.
      var at = -1;
      for (final (i, m) in arranged.indexed) {
        if (m.isSlot) continue;
        final start = m.startsAt;
        if (start != null && NepalTime.dateOf(start).isBefore(day)) at = i + 1;
      }
      if (at == -1) {
        for (final (i, m) in arranged.indexed) {
          final start = m.startsAt;
          if (!m.isSlot && start != null) {
            at = i;
            break;
          }
        }
      }
      if (at == -1) {
        // Keep its place relative to the items it came after.
        final before = modules.indexOf(notice);
        at = 0;
        for (final (i, m) in arranged.indexed) {
          if (modules.indexOf(m) < before) at = i + 1;
        }
      }
      // Several notices on one day stay in their own order.
      while (at < arranged.length &&
          isDatedNotice(arranged[at]) &&
          NepalTime.dateOf(arranged[at].liveStartedAt!) == day) {
        at++;
      }
      arranged.insert(at, notice);
    }
    return arranged;
  }

  /// The module a deep link names, slot cards included — a
  /// `class_rescheduled` notification points at the notice itself.
  CourseModuleModel? _moduleById(List<CourseModuleModel> all, int? id) {
    if (id == null) return null;
    for (final m in all) {
      if (m.id == id) return m;
    }
    return null;
  }

  CourseModuleModel? _currentModule(List<CourseModuleModel> all) {
    for (final m in all) {
      if (m.isCurrent && !m.isSlot) return m;
    }
    return null;
  }

  /// Fills in dates for the guess and the class either side of it, so
  /// [_dayToOpen] can tell which one runs today. Merges into [modules] in
  /// place and returns the ids it fetched.
  ///
  /// `/modules` only dates a class once it has run (`liveStartedAt`), and the
  /// status alone can't place today: on the afternoon of D10 it reads
  /// `completed` like D9 does, and the server's `isCurrent` has already moved
  /// on to D11. One neighbour either side covers that, and a stale
  /// `isCurrent` left on yesterday's class. Nothing is asked when the guess is
  /// live or already dated today, and never for a locked class (the endpoint
  /// answers 403) or a slot card.
  Future<Set<int>> _dateAroundGuess(
    int courseId,
    List<CourseModuleModel> modules,
  ) async {
    final guess = _dayToOpen(modules);
    if (guess == null || guess.isLive || guess.isDatedToday) return const {};
    final classes = modules.where((m) => !m.isSlot).toList();
    final at = classes.indexOf(guess);
    final wanted = [
      for (var i = at - 1; i <= at + 1; i++)
        if (i >= 0 &&
            i < classes.length &&
            classes[i].isUnlocked &&
            classes[i].startsAt == null)
          classes[i].id,
    ];
    if (wanted.isEmpty) return const {};

    final results = await Future.wait([
      for (final id in wanted)
        _service.fetchModuleDetail(courseId: courseId, moduleId: id),
    ]);
    final fetched = <int>{};
    for (final (i, result) in results.indexed) {
      final detail = result.dataOrNull;
      if (detail == null) continue;
      final index = modules.indexWhere((m) => m.id == wanted[i]);
      modules[index] = modules[index].mergeDetail(detail);
      fetched.add(wanted[i]);
    }
    return fetched;
  }

  /// The day to open on, in the order a student would look for it:
  ///
  /// 1. the class that's live right now;
  /// 2. today's class, by date — the first of the day not yet over, else the
  ///    last, so a morning class that has already run still counts;
  /// 3. the server's pick (`isCurrent`);
  /// 4. the next class due to start, by date;
  /// 5. the first class neither finished nor cancelled;
  /// 6. the last class, for a cohort that has wrapped up.
  ///
  /// A locked class isn't skipped: today's class is still today's, and its
  /// hero is where the student finds out what unlocks it.
  CourseModuleModel? _dayToOpen(List<CourseModuleModel> all) {
    final classes = all.where((m) => !m.isSlot).toList();
    if (classes.isEmpty) return null;

    for (final m in classes) {
      if (m.isLive) return m;
    }
    final today = classes.where((m) => m.isDatedToday).toList();
    if (today.isNotEmpty) {
      for (final m in today) {
        if (!_isOver(m)) return m;
      }
      return today.last;
    }
    final current = _currentModule(classes);
    if (current != null) return current;
    final next = _nextByDate(classes);
    if (next != null) return next;
    for (final m in classes) {
      if (!_isOver(m)) return m;
    }
    return classes.last;
  }

  /// The earliest class dated after now, cancelled ones aside.
  CourseModuleModel? _nextByDate(List<CourseModuleModel> classes) {
    final now = DateTime.now();
    CourseModuleModel? next;
    for (final m in classes) {
      final at = m.startsAt?.toLocal();
      if (at == null || !at.isAfter(now) || _isCancelled(m)) continue;
      if (next == null || at.isBefore(next.startsAt!.toLocal())) next = m;
    }
    return next;
  }

  bool _isOver(CourseModuleModel m) => m.isLiveCompleted || _isCancelled(m);

  bool _isCancelled(CourseModuleModel m) {
    final state = m.liveState?.trim().toLowerCase();
    return state == 'cancelled' || state == 'canceled';
  }

  (int?, int?) _firstLesson(List<CourseSectionSummary> sections) {
    for (final s in sections) {
      if (s.lessons.isNotEmpty) return (s.id, s.lessons.first.id);
    }
    return (sections.isNotEmpty ? sections.first.id : null, null);
  }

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
      state.copyWith(
        selectedModuleId: moduleId,
        mode: LearnMode.liveClasses,
        // A deep link's tab/item belonged to the class it opened on.
        clearFocus: moduleId != state.selectedModuleId,
      ),
    );
    _fetchModuleDetail(moduleId);
  }

  bool _refreshing = false;

  /// Re-reads the class list, bundles and progress without a loading state,
  /// keeping the selected class, then refreshes that class's detail (the
  /// join link only comes on the detail). Used when the app returns to the
  /// foreground, while waiting for a class to open, and when a class is
  /// rescheduled — anything that may have changed which classes are unlocked
  /// or joinable. A failed refresh leaves what's on screen alone.
  Future<void> refresh() async {
    final courseId = _courseId;
    if (courseId == null || _refreshing) return;
    if (state.status != LearnStatus.success) {
      if (state.status == LearnStatus.failure) await retry();
      return;
    }
    _refreshing = true;
    try {
      final modulesFuture = _service.fetchModules(courseId);
      final bundlesFuture = _service.fetchCourseBundles(courseId);
      final progressFuture = _service.fetchCourseProgress(courseId);
      final fresh = (await modulesFuture).dataOrNull;
      final bundles = (await bundlesFuture).dataOrNull;
      final progress = (await progressFuture).dataOrNull;
      if (isClosed || fresh == null) return;

      // The list omits what only the detail carries (the join link, notes on
      // the class); keep what's already been fetched for classes still in
      // the feed, but let the list's access, status and times win.
      final previous = {for (final m in state.modules) m.id: m};
      final modules = [
        for (final m in arrangeFeed(fresh))
          if (previous[m.id] case final old?)
            old.withListFields(m)
          else
            m,
      ];
      final selected = state.selectedModuleId;
      final stillThere = modules.any((m) => m.id == selected);
      safeEmit(
        state.copyWith(
          modules: modules,
          bundles: bundles,
          progress: progress,
          selectedModuleId: stillThere ? selected : _dayToOpen(modules)?.id,
        ),
      );
      final now = state.selectedModuleId;
      if (now != null) await _fetchModuleDetail(now);
    } finally {
      _refreshing = false;
    }
  }

  void selectLesson(int sectionId, int lessonId) => safeEmit(
    state.copyWith(
      selectedSectionId: sectionId,
      selectedLessonId: lessonId,
      mode: LearnMode.courseContent,
    ),
  );

  void setMode(LearnMode mode) => safeEmit(state.copyWith(mode: mode));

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
