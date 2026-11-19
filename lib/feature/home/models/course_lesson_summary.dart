/// A lesson as nested inside a section on `GET /courses/:id/preview`.
///
/// Also the lesson shape of `GET /courses/:courseId/curriculum`.
///
/// [videoUrl] is only populated for lessons the caller may watch (free previews
/// or an unlocked/enrolled course). Null does **not** mean locked on its own —
/// a lesson with no video uploaded has none either. [hasVideo] and the
/// server's `isLocked` tell the two apart.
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
    this.hasVideo = true,
    this.serverIsLocked,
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

  /// A video is uploaded for this lesson, whether or not the caller may watch
  /// it. Absent on an older payload, where every lesson was a video — so it
  /// defaults to true and the old lock behaviour holds.
  final bool hasVideo;

  /// The server's `isLocked`. Null on a payload that predates the field.
  final bool? serverIsLocked;

  /// Whether this lesson can be watched right now.
  ///
  /// The server is authoritative here: it strips [videoUrl] for lessons the
  /// caller may not access, so a URL being present *is* the unlock signal —
  /// don't infer it from [isFreePreview] or the sign-in state.
  bool get isPlayable => (videoUrl?.trim().isNotEmpty) ?? false;

  /// Locked: there is a video behind this lesson the caller may not watch yet.
  /// A lesson without a video is never locked — it's a plain row. Read the
  /// server's `isLocked` when sent; an older payload falls back to "no URL".
  bool get isLocked => hasVideo && (serverIsLocked ?? !isPlayable);

  /// Nothing to play and nothing to unlock: drawn as a plain row, with no lock
  /// and no play button.
  bool get isPlain => !isPlayable && !isLocked;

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
      hasVideo: json['hasVideo'] as bool? ?? true,
      serverIsLocked: json['isLocked'] as bool?,
    );
  }
}
