import 'file_ref.dart';

/// An assignment on a module — `GET /modules/:id/assignments`, and nested inside
/// a submission's `assignment`.
class ModuleAssignmentModel {
  const ModuleAssignmentModel({
    required this.id,
    required this.title,
    this.moduleId,
    this.description,
    this.dueAt,
    this.maxScore,
    this.files = const [],
    this.order,
  });

  final int id;
  final int? moduleId;
  final String title;
  final String? description;
  final DateTime? dueAt;
  final num? maxScore;

  /// Instructor-provided brief/attachments.
  final List<FileRef> files;
  final int? order;

  factory ModuleAssignmentModel.fromJson(Map<String, dynamic> json) {
    return ModuleAssignmentModel(
      id: json['id'] as int? ?? 0,
      moduleId: json['moduleId'] as int?,
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      dueAt: DateTime.tryParse(json['dueAt'] as String? ?? ''),
      maxScore: json['maxScore'] as num?,
      files: FileRef.listFromJson(json['files']),
      order: json['order'] as int?,
    );
  }

  static List<ModuleAssignmentModel> listFromJson(dynamic json) {
    if (json is! List) return const [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(ModuleAssignmentModel.fromJson)
        .toList();
  }
}
