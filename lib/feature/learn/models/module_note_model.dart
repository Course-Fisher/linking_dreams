import 'file_ref.dart';

/// An instructor note attached to a module — `GET /modules/:id/notes`.
/// [content] is HTML (render with `stripHtml`).
class ModuleNoteModel {
  const ModuleNoteModel({
    required this.id,
    required this.title,
    required this.content,
    this.moduleId,
    this.files = const [],
    this.createdAt,
  });

  final int id;
  final int? moduleId;
  final String title;
  final String content;
  final List<FileRef> files;
  final DateTime? createdAt;

  factory ModuleNoteModel.fromJson(Map<String, dynamic> json) {
    return ModuleNoteModel(
      id: json['id'] as int? ?? 0,
      moduleId: json['moduleId'] as int?,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      files: FileRef.listFromJson(json['files']),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
