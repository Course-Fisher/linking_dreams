/// A course review from `GET /courses/:id/reviews` (also embedded in the
/// course preview response as `reviews[]`).
///
/// The backend's exact review shape isn't documented, so the reviewer name
/// checks a couple of likely key names.
class ReviewModel {
  const ReviewModel({
    required this.id,
    required this.rating,
    this.comment,
    this.studentId,
    this.studentName,
    this.createdAt,
  });

  final int id;
  final int rating;
  final String? comment;

  /// The reviewer's user id, normalised to a string — the backend sends an int
  /// here while the signed-in `AuthUser.id` is a string; the two are compared
  /// to spot "this is my review" (no `myReview` field ships on the course yet).
  final String? studentId;

  final String? studentName;
  final DateTime? createdAt;

  factory ReviewModel.fromJson(Map<String, dynamic> json) {
    // Matched as a bare `Map`: a freshly decoded body gives
    // `Map<String, dynamic>`, but a cached or re-spread map arrives as
    // `Map<dynamic, dynamic>` and would silently fall through to null.
    final raw = json['student'] ?? json['user'];
    final student = raw is Map ? Map<String, dynamic>.from(raw) : null;
    return ReviewModel(
      id: json['id'] as int? ?? 0,
      rating: json['rating'] as int? ?? 0,
      comment: json['comment'] as String?,
      studentId: (student?['id'] ?? json['studentId'] ?? json['userId'])
          ?.toString(),
      studentName:
          student?['name'] as String? ?? json['studentName'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
