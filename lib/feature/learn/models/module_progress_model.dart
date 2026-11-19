/// The student's progress on a single module — `GET /modules/:id/progress/me`.
class ModuleProgressModel {
  const ModuleProgressModel({
    required this.moduleId,
    this.isCompleted = false,
    this.watchedSeconds = 0,
    this.completedAt,
  });

  final int moduleId;
  final bool isCompleted;
  final int watchedSeconds;
  final DateTime? completedAt;

  factory ModuleProgressModel.fromJson(Map<String, dynamic> json) {
    return ModuleProgressModel(
      moduleId: json['moduleId'] as int? ?? 0,
      isCompleted: json['isCompleted'] as bool? ?? false,
      watchedSeconds: json['watchedSeconds'] as int? ?? 0,
      completedAt: DateTime.tryParse(json['completedAt'] as String? ?? ''),
    );
  }
}
