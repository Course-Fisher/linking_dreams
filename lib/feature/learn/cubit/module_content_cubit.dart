import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'module_content_state.dart';

/// Loads the content behind the Live Classes sub-tabs (Notes / Resources /
/// Assignments / Announcements) and the per-module progress for the currently
/// selected module. Reloaded by the screen whenever the selection changes.
class ModuleContentCubit extends AppCubit<ModuleContentState> {
  ModuleContentCubit(this._service) : super(const ModuleContentState());

  final LearnService _service;

  /// Loads everything attached to [moduleId]. Pass [courseId] to also pull the
  /// student's assignment submissions, so the caller can render submit state
  /// without a `LearnCubit` (the course-detail day panel does this).
  Future<void> load(int moduleId, {int? courseId}) async {
    // Already showing this module — don't refetch on a rebuild.
    if (state.moduleId == moduleId &&
        state.status == ModuleContentStatus.success) {
      return;
    }
    emit(
      ModuleContentState(
        status: ModuleContentStatus.loading,
        moduleId: moduleId,
      ),
    );

    final notesFuture = _service.fetchModuleNotes(moduleId);
    final resourcesFuture = _service.fetchModuleResources(moduleId);
    final assignmentsFuture = _service.fetchModuleAssignments(moduleId);
    final announcementsFuture = _service.fetchModuleAnnouncements(moduleId);
    final progressFuture = _service.fetchModuleProgress(moduleId);
    final submissionsFuture = courseId == null
        ? null
        : _service.fetchMyAssignmentSubmissions(courseId);

    final notes = await notesFuture;
    final resources = await resourcesFuture;
    final assignments = await assignmentsFuture;
    final announcements = await announcementsFuture;
    final progress = await progressFuture;
    final submissions = await submissionsFuture;
    if (isClosed || state.moduleId != moduleId) return;

    safeEmit(
      ModuleContentState(
        status: ModuleContentStatus.success,
        moduleId: moduleId,
        notes: notes.dataOrNull ?? const [],
        resources: resources.dataOrNull ?? const [],
        assignments: assignments.dataOrNull ?? const [],
        announcements: announcements.dataOrNull ?? const [],
        progress: progress.dataOrNull,
        submissionsByAssignmentId: {
          for (final s in submissions?.dataOrNull ?? const [])
            s.assignmentId: s,
        },
      ),
    );
  }

  /// Submits [notes] for [assignmentId]; on success folds the returned
  /// submission into the map so the tile reflects it. Returns whether it worked.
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
}
