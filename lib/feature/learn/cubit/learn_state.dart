part of 'learn_cubit.dart';

enum LearnStatus { loading, success, failure }

/// Which content universe the player is showing.
enum LearnMode { liveClasses, courseContent }

class LearnState {
  const LearnState({
    this.status = LearnStatus.loading,
    this.failure,
    this.courseTitle = '',
    this.modules = const [],
    this.offers = const [],
    this.sections = const [],
    this.progress,
    this.submissionsByAssignmentId = const {},
    this.mode = LearnMode.liveClasses,
    this.selectedModuleId,
    this.selectedSectionId,
    this.selectedLessonId,
  });

  final LearnStatus status;
  final Failure? failure;
  final String courseTitle;

  /// Live Classes, in display order — one Day tab each. Excludes offers.
  final List<CourseModuleModel> modules;

  /// Promo `type: "offer"` cards from the same feed. Kept out of [modules] so
  /// they never become a Day tab or get auto-selected as the opening class.
  final List<CourseModuleModel> offers;

  /// Course Content: sections → lessons.
  final List<CourseSectionSummary> sections;
  final CourseProgressModel? progress;
  final Map<int, AssignmentSubmissionModel> submissionsByAssignmentId;

  final LearnMode mode;
  final int? selectedModuleId;
  final int? selectedSectionId;
  final int? selectedLessonId;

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
      if (m == null || !m.isUnlocked) return null;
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
    String? courseTitle,
    List<CourseModuleModel>? modules,
    List<CourseModuleModel>? offers,
    List<CourseSectionSummary>? sections,
    CourseProgressModel? progress,
    Map<int, AssignmentSubmissionModel>? submissionsByAssignmentId,
    LearnMode? mode,
    int? selectedModuleId,
    int? selectedSectionId,
    int? selectedLessonId,
  }) {
    return LearnState(
      status: status ?? this.status,
      failure: failure ?? this.failure,
      courseTitle: courseTitle ?? this.courseTitle,
      modules: modules ?? this.modules,
      offers: offers ?? this.offers,
      sections: sections ?? this.sections,
      progress: progress ?? this.progress,
      submissionsByAssignmentId:
          submissionsByAssignmentId ?? this.submissionsByAssignmentId,
      mode: mode ?? this.mode,
      selectedModuleId: selectedModuleId ?? this.selectedModuleId,
      selectedSectionId: selectedSectionId ?? this.selectedSectionId,
      selectedLessonId: selectedLessonId ?? this.selectedLessonId,
    );
  }
}
