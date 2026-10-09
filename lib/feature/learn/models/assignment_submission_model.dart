import 'file_ref.dart';
import 'module_assignment_model.dart';

/// A student's submission for a module assignment. Returned by
/// `POST /module-assignments/:id/submissions` and listed by
/// `GET /courses/:id/module-assignments/submissions/mine` (where it embeds the
/// `assignment`).
///
/// Re-submitting overwrites and resets [status] to `submitted`; once graded,
/// [status] is `graded`, [score] may be set, and [feedback] (from
/// `metadata.feedback`) may appear.
class AssignmentSubmissionModel {
  const AssignmentSubmissionModel({
    required this.id,
    required this.assignmentId,
    required this.status,
    this.score,
    this.gradedAt,
    this.submittedAt,
    this.files = const [],
    this.metadata = const {},
    this.assignment,
    this.text,
    this.links = const [],
  });

  final String? text;

  /// Links the student attached (`links[]`).
  final List<String> links;

  final int id;
  final int assignmentId;

  /// `submitted` | `graded`.
  final String status;
  final String? score;
  final DateTime? gradedAt;
  final DateTime? submittedAt;
  final List<FileRef> files;
  final Map<String, dynamic> metadata;

  /// Present on the "submissions/mine" list.
  final ModuleAssignmentModel? assignment;

  bool get isGraded => status == 'graded';

  /// The written part of the submission — `text` on the new multipart shape,
  /// `metadata.notes` on the old one.
  String? get notes => text ?? metadata['notes'] as String?;

  String? get feedback => metadata['feedback'] as String?;

  factory AssignmentSubmissionModel.fromJson(Map<String, dynamic> json) {
    return AssignmentSubmissionModel(
      id: json['id'] as int? ?? 0,
      assignmentId: json['assignmentId'] as int? ?? 0,
      status: json['status'] as String? ?? 'submitted',
      score: json['score']?.toString(),
      gradedAt: DateTime.tryParse(json['gradedAt'] as String? ?? ''),
      submittedAt: DateTime.tryParse(json['submittedAt'] as String? ?? ''),
      files: FileRef.listFromJson(json['files']),
      metadata: (json['metadata'] as Map?)?.cast<String, dynamic>() ?? const {},
      text: (json['text'] ?? json['notes'])?.toString(),
      links:
          (json['links'] as List<dynamic>?)
              ?.map((e) => e?.toString() ?? '')
              .where((e) => e.trim().isNotEmpty)
              .toList() ??
          const [],
      assignment: json['assignment'] is Map<String, dynamic>
          ? ModuleAssignmentModel.fromJson(
              json['assignment'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  static List<AssignmentSubmissionModel> listFromJson(dynamic json) {
    if (json is! List) return const [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(AssignmentSubmissionModel.fromJson)
        .toList();
  }
}
