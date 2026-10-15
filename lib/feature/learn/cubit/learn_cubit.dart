import 'dart:io';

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
    final modules = [...?modulesResult.dataOrNull];
    if (modules.any((m) => m.order != null)) {
      modules.sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));
    }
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
    // this course — a stale or cross-course link falls back to the first
    // playable class rather than opening on nothing.
    // Otherwise open on the day the student is actually on — a student coming
    // back on day 8 wants day 8, not day 1. The server names that class
    // (`isCurrent`); a feed without one (every class done, or an older
    // payload) gets the same rule worked out locally.
    final deepLinked = _moduleById(modules, initialModuleId);
    final firstModule =
        deepLinked ?? _currentModule(modules) ?? _dayToOpen(modules);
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
      ),
    );

    if (firstModule != null) {
      _fetchModuleDetail(firstModule.id);
    }
  }

  CourseModuleModel? _moduleById(List<CourseModuleModel> all, int? id) {
    if (id == null) return null;
    for (final m in all) {
      if (m.id == id && !m.isSlot) return m;
    }
    return null;
  }

  CourseModuleModel? _currentModule(List<CourseModuleModel> all) {
    for (final m in all) {
      if (m.isCurrent && !m.isSlot) return m;
    }
    return null;
  }

  CourseModuleModel? _dayToOpen(List<CourseModuleModel> all) {
    final classes = all.where((m) => !m.isSlot).toList();
    if (classes.isEmpty) return null;

    for (final m in classes) {
      if (m.isLive) return m;
    }
    for (final m in classes) {
      if (!_isOver(m)) return m;
    }
    return classes.last;
  }

  bool _isOver(CourseModuleModel m) {
    if (m.isLiveCompleted) return true;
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
