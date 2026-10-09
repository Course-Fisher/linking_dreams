import 'dart:io';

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

  /// Loads everything attached to [moduleId] into this cubit's state. Pass
  /// [courseId] to also pull the student's assignment submissions, so the
  /// caller can render submit state without a `LearnCubit`. Pass [force] to
  /// refetch a module that is already loaded (a retry).
  Future<void> load(int moduleId, {int? courseId, bool force = false}) async {
    // Already showing this module — don't refetch on a rebuild. A slot left by
    // [showEmpty] is the exception: it holds no fetched content, so a module
    // that has since unlocked must still go to the network.
    if (!force &&
        state.moduleId == moduleId &&
        state.status == ModuleContentStatus.success &&
        !state.locked) {
      return;
    }
    emit(
      ModuleContentState(
        status: ModuleContentStatus.loading,
        moduleId: moduleId,
      ),
    );

    final content = await fetch(moduleId, courseId: courseId);
    // A newer selection won the race — its own load owns the state now.
    if (state.moduleId != moduleId) return;
    safeEmit(content);
  }

  /// Hands [moduleId] an empty slot without touching the network — for modules
  /// whose content the student can't have (a locked class) or that don't have
  /// any (a promo `offer` card, which renders its own card instead of the
  /// sub-tabs). Without this the previous module's notes would sit under the
  /// new selection.
  ///
  /// [locked] tells the UI *why* the lists are empty, and lets a later [load]
  /// see past the dedupe if the class unlocks.
  void showEmpty(int moduleId, {bool locked = false}) => safeEmit(
    ModuleContentState(
      status: ModuleContentStatus.success,
      moduleId: moduleId,
      locked: locked,
    ),
  );

  /// Drops to an empty slot with no module at all — for a course whose Live
  /// Classes feed is empty, where there is nothing to select and so nothing to
  /// fetch.
  ///
  /// Without this the cubit sits on [ModuleContentStatus.idle] forever and the
  /// sub-tabs shimmer for a load that is never coming. A null [state.moduleId]
  /// on a `success` is what tells the UI to say "no classes" rather than
  /// "no notes for this class".
  void clear() =>
      safeEmit(const ModuleContentState(status: ModuleContentStatus.success));

  /// Fetches everything attached to [moduleId] and *returns* it without
  /// touching this cubit's state.
  ///
  /// Callers that keep more than one module on screen at once (the
  /// course-detail curriculum, where several days can be expanded together)
  /// must use this and cache the result themselves: the cubit's state is a
  /// single slot describing one module, so two overlapping [load] calls cancel
  /// each other and the loser is left on its skeleton forever.
  Future<ModuleContentState> fetch(int moduleId, {int? courseId}) async {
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

    // Each list is optional on its own — a day simply may not have notes. Only
    // when every request failed is this a genuine failure rather than an empty
    // module, and only then is a retry worth offering.
    final allFailed =
        notes.isFailure &&
        resources.isFailure &&
        assignments.isFailure &&
        announcements.isFailure;

    return ModuleContentState(
      status: allFailed
          ? ModuleContentStatus.failure
          : ModuleContentStatus.success,
      moduleId: moduleId,
      notes: notes.dataOrNull ?? const [],
      resources: resources.dataOrNull ?? const [],
      assignments: assignments.dataOrNull ?? const [],
      announcements: announcements.dataOrNull ?? const [],
      progress: progress.dataOrNull,
      submissionsByAssignmentId: {
        for (final s in submissions?.dataOrNull ?? const []) s.assignmentId: s,
      },
    );
  }

  /// Submits [notes] for [assignmentId]; on success folds the returned
  /// submission into this cubit's state so the tile reflects it. Returns the
  /// saved submission (null when the POST failed) — callers holding their own
  /// cache of the content need it to update their copy too.
  Future<AssignmentSubmissionModel?> submitAssignment(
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
        return submission;
      },
      failure: (_) => null,
    );
  }
}
