part of 'module_content_cubit.dart';

/// [failure] means *everything* the module hangs off of failed to load (i.e.
/// the request itself failed), not that the module is empty — an empty module
/// is a [success] with empty lists.
enum ModuleContentStatus { idle, loading, success, failure }

/// The per-module content behind the Live Classes sub-tabs. Each list loads
/// independently and is simply empty when the module has none (or is locked).
class ModuleContentState {
  const ModuleContentState({
    this.status = ModuleContentStatus.idle,
    this.moduleId,
    this.locked = false,
    this.notes = const [],
    this.resources = const [],
    this.assignments = const [],
    this.announcements = const [],
    this.progress,
    this.submissionsByAssignmentId = const {},
  });

  final ModuleContentStatus status;
  final int? moduleId;

  /// This module was never fetched because it's locked to the student — the
  /// empty lists below mean "not yours yet", not "the class has nothing".
  final bool locked;
  final List<ModuleNoteModel> notes;
  final List<ModuleResourceModel> resources;
  final List<ModuleAssignmentModel> assignments;
  final List<ModuleAnnouncementModel> announcements;
  final ModuleProgressModel? progress;

  /// The student's own submissions, keyed by assignment — only populated when
  /// [ModuleContentCubit.load] was given a `courseId` (the course-detail day
  /// panel). The learn screen keeps its own course-wide map on `LearnCubit`.
  final Map<int, AssignmentSubmissionModel> submissionsByAssignmentId;

  bool get isCompleted => progress?.isCompleted ?? false;

  AssignmentSubmissionModel? submissionFor(int assignmentId) =>
      submissionsByAssignmentId[assignmentId];

  ModuleContentState copyWith({
    ModuleContentStatus? status,
    int? moduleId,
    bool? locked,
    List<ModuleNoteModel>? notes,
    List<ModuleResourceModel>? resources,
    List<ModuleAssignmentModel>? assignments,
    List<ModuleAnnouncementModel>? announcements,
    ModuleProgressModel? progress,
    Map<int, AssignmentSubmissionModel>? submissionsByAssignmentId,
  }) {
    return ModuleContentState(
      status: status ?? this.status,
      moduleId: moduleId ?? this.moduleId,
      locked: locked ?? this.locked,
      notes: notes ?? this.notes,
      resources: resources ?? this.resources,
      assignments: assignments ?? this.assignments,
      announcements: announcements ?? this.announcements,
      progress: progress ?? this.progress,
      submissionsByAssignmentId:
          submissionsByAssignmentId ?? this.submissionsByAssignmentId,
    );
  }
}
