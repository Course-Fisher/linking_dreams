/// A course review from `GET /courses/:id/reviews`.
///
/// The backend's exact review shape isn't documented, so the reviewer name
/// checks a couple of likely key names.
class ReviewModel {
  const ReviewModel({
    required this.id,
    required this.rating,
    this.comment,
    this.studentName,
    this.createdAt,
  });

  final int id;
  final int rating;
  final String? comment;
  final String? studentName;
  final DateTime? createdAt;

  factory ReviewModel.fromJson(Map<String, dynamic> json) {
    final student = json['student'] as Map<String, dynamic>?;
    return ReviewModel(
      id: json['id'] as int? ?? 0,
      rating: json['rating'] as int? ?? 0,
      comment: json['comment'] as String?,
      studentName:
          student?['name'] as String? ?? json['studentName'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
