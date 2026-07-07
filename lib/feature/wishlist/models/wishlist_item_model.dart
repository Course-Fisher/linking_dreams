import '../../home/models/index.dart';

/// A saved course from `GET /wishlists`. [id] is the wishlist *entry* id used
/// for `DELETE /wishlists/:id`, distinct from the course id.
class WishlistItemModel {
  const WishlistItemModel({
    required this.id,
    required this.course,
  });

  final int id;
  final CourseModel course;

  factory WishlistItemModel.fromJson(Map<String, dynamic> json) {
    // The course may be nested under `course`, or the entry may itself be the
    // course payload with a separate `wishlistId`.
    final courseJson = json['course'] is Map<String, dynamic>
        ? json['course'] as Map<String, dynamic>
        : json;
    return WishlistItemModel(
      id: json['id'] as int? ?? json['wishlistId'] as int? ?? 0,
      course: CourseModel.fromJson(courseJson),
    );
  }
}
