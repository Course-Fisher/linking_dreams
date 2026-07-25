/// A lesson as nested inside a section on `GET /courses/:id/preview`.
///
/// [videoUrl] is only populated for lessons the caller may watch (free previews
/// or an unlocked/enrolled course) — null means locked, not missing.
class CourseLessonSummary {
  const CourseLessonSummary({
    required this.id,
    required this.title,
    this.description,
    this.order,
    this.type,
    this.isFreePreview = false,
    this.videoUrl,
    this.videoDuration,
  });

  final int id;
  final String title;
  final String? description;
  final int? order;

  /// `video` | `article` | … — drives the row icon.
  final String? type;
  final bool isFreePreview;
  final String? videoUrl;

  /// Runtime in seconds, when the backend knows it.
  final int? videoDuration;

  /// Whether this lesson can be watched right now.
  ///
  /// The server is authoritative here: it strips [videoUrl] for lessons the
  /// caller may not access, so a URL being present *is* the unlock signal —
  /// don't infer it from [isFreePreview] or the sign-in state.
  bool get isPlayable => (videoUrl?.trim().isNotEmpty) ?? false;

  /// Locked: no playable URL came back for this lesson.
  bool get isLocked => !isPlayable;

  /// Playable right now *and* flagged as a free preview — the "Preview" tag.
  bool get isPlayablePreview => isFreePreview && isPlayable;

  /// [videoDuration] formatted as "12:05", or null when unknown.
  String? get formattedDuration {
    final seconds = videoDuration;
    if (seconds == null || seconds <= 0) return null;
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  factory CourseLessonSummary.fromJson(Map<String, dynamic> json) {
    return CourseLessonSummary(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      order: json['order'] as int?,
      type: json['type'] as String?,
      isFreePreview: json['isFreePreview'] as bool? ?? false,
      videoUrl: json['videoUrl'] as String?,
      videoDuration: json['videoDuration'] as int?,
    );
  }
}
