/// A group of [CourseModuleModel]s sharing a `bundleId` — one accordion
/// section on the course-detail curriculum.
class ModuleBundle {
  const ModuleBundle({required this.bundleId, required this.modules});

  final int? bundleId;
  final List<CourseModuleModel> modules;

  int get lectureCount => modules.length;
  bool get isFullyUnlocked => modules.every((m) => m.isUnlocked);
}

/// Lifecycle of a cohort [CourseModuleModel] (a live class).
enum ModuleStatus {
  /// Upcoming — not started yet; has a [CourseModuleModel.joinClassUrl].
  scheduled,

  /// Happening now.
  live,

  /// Finished — usually has a [CourseModuleModel.recordedClassUrl] to watch.
  completed,
  unknown;

  factory ModuleStatus.fromJson(String? value) => switch (value) {
    'scheduled' => ModuleStatus.scheduled,
    'live' => ModuleStatus.live,
    'completed' => ModuleStatus.completed,
    _ => ModuleStatus.unknown,
  };
}

/// A single course module from `GET /courses/:id/modules` — the cohort's unit
/// of content, either an upcoming live class (join link) or a finished one with
/// a recording. Modules are grouped into bundles via [bundleId].
///
/// Access is explicit: [isUnlocked] is the server's authoritative answer —
/// don't infer it from URLs or the sign-in state.
class CourseModuleModel {
  const CourseModuleModel({
    required this.id,
    required this.title,
    this.courseId,
    this.bundleId,
    this.description,
    this.order,
    this.type,
    this.joinClassUrl,
    this.recordedClassUrl,
    this.startTime,
    this.endTime,
    this.isPublished = true,
    this.status = ModuleStatus.unknown,
    this.isUnlocked = false,
  });

  final int id;
  final int? courseId;

  /// Groups modules into sections/bundles — used to render the accordion.
  final int? bundleId;
  final String title;
  final String? description;
  final int? order;
  final String? type;

  /// Live-class link (Google Meet) for a [ModuleStatus.scheduled]/[live] module.
  final String? joinClassUrl;

  /// Recording (YouTube) for a [ModuleStatus.completed] module.
  final String? recordedClassUrl;
  final DateTime? startTime;
  final DateTime? endTime;
  final bool isPublished;
  final ModuleStatus status;
  final bool isUnlocked;

  bool get isLocked => !isUnlocked;

  bool get hasRecording =>
      recordedClassUrl != null && recordedClassUrl!.trim().isNotEmpty;

  bool get hasLiveClass =>
      joinClassUrl != null && joinClassUrl!.trim().isNotEmpty;

  bool get isScheduled => status == ModuleStatus.scheduled;
  bool get isLive => status == ModuleStatus.live;
  bool get isCompleted => status == ModuleStatus.completed;

  /// Whether tapping the module does something right now: watch the recording,
  /// or join the live class (only when unlocked).
  bool get isPlayable =>
      isUnlocked && (hasRecording || (isLive && hasLiveClass));

  factory CourseModuleModel.fromJson(Map<String, dynamic> json) {
    return CourseModuleModel(
      id: json['id'] as int? ?? 0,
      courseId: json['courseId'] as int?,
      bundleId: json['bundleId'] as int?,
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      order: json['order'] as int?,
      type: json['type'] as String?,
      joinClassUrl: json['joinClassUrl'] as String?,
      recordedClassUrl: json['recordedClassUrl'] as String?,
      startTime: DateTime.tryParse(json['startTime'] as String? ?? ''),
      endTime: DateTime.tryParse(json['endTime'] as String? ?? ''),
      isPublished: json['isPublished'] as bool? ?? true,
      status: ModuleStatus.fromJson(json['status'] as String?),
      isUnlocked: json['isUnlocked'] as bool? ?? false,
    );
  }
}
