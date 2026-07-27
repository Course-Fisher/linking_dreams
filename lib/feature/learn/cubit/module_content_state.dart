part of 'module_content_cubit.dart';

enum ModuleContentStatus { idle, loading, success }

/// The per-module content behind the Live Classes sub-tabs. Each list loads
/// independently and is simply empty when the module has none (or is locked).
class ModuleContentState {
  const ModuleContentState({
    this.status = ModuleContentStatus.idle,
    this.moduleId,
    this.notes = const [],
    this.resources = const [],
    this.assignments = const [],
    this.announcements = const [],
    this.progress,
  });

  final ModuleContentStatus status;
  final int? moduleId;
  final List<ModuleNoteModel> notes;
  final List<ModuleResourceModel> resources;
  final List<ModuleAssignmentModel> assignments;
  final List<ModuleAnnouncementModel> announcements;
  final ModuleProgressModel? progress;

  bool get isCompleted => progress?.isCompleted ?? false;
}
