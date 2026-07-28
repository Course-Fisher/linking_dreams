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

  Future<void> load(int courseId, {String courseTitle = ''}) async {
    _courseId = courseId;
    emit(LearnState(status: LearnStatus.loading, courseTitle: courseTitle));

    final modulesFuture = _service.fetchModules(courseId);
    final curriculumFuture = _service.fetchCurriculum(courseId);
    final progressFuture = _service.fetchCourseProgress(courseId);
    final submissionsFuture = _service.fetchMyAssignmentSubmissions(courseId);

    final modulesResult = await modulesFuture;
    final curriculumResult = await curriculumFuture;
    final progressResult = await progressFuture;
    final submissionsResult = await submissionsFuture;
    if (isClosed) return;

    final modules = [...?modulesResult.dataOrNull]
      ..sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));
    final sections =
        curriculumResult.dataOrNull ?? const <CourseSectionSummary>[];

    // Nothing to show at all → surface the modules failure.
    if (modules.isEmpty && sections.isEmpty) {
      safeEmit(
        LearnState(
          status: LearnStatus.failure,
          courseTitle: courseTitle,
          failure: modulesResult is ResultFailure<List<CourseModuleModel>>
              ? modulesResult.failure
              : (curriculumResult as ResultFailure<List<CourseSectionSummary>>?)
                    ?.failure,
        ),
      );
      return;
    }

    final firstModule = _firstPlayableModule(modules);
    final (firstSectionId, firstLessonId) = _firstLesson(sections);

    safeEmit(
      LearnState(
        status: LearnStatus.success,
        courseTitle: courseTitle,
        modules: modules,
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
  }

  /// Prefer the first unlocked module that actually has a recording, then the
  /// first unlocked one, then just the first.
  CourseModuleModel? _firstPlayableModule(List<CourseModuleModel> modules) {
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

  void selectModule(int moduleId) => safeEmit(
    state.copyWith(selectedModuleId: moduleId, mode: LearnMode.liveClasses),
  );

  void selectLesson(int sectionId, int lessonId) => safeEmit(
    state.copyWith(
      selectedSectionId: sectionId,
      selectedLessonId: lessonId,
      mode: LearnMode.courseContent,
    ),
  );

  void setMode(LearnMode mode) => safeEmit(state.copyWith(mode: mode));

  /// Submits [notes] for [assignmentId]; on success folds the returned
  /// submission into the map so the tab reflects it. Returns whether it worked.
  Future<bool> submitAssignment(int assignmentId, String notes) async {
    final result = await _service.submitAssignment(assignmentId, notes: notes);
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

  Future<void> retry() async {
    final courseId = _courseId;
    if (courseId != null) await load(courseId, courseTitle: state.courseTitle);
  }
}
