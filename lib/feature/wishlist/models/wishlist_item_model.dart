import '../../home/models/index.dart';

/// A saved course from `GET /wishlists`. [id] is the wishlist *entry* id used
/// for `DELETE /wishlists/:id`, distinct from the course id.
class WishlistItemModel {
  const WishlistItemModel({required this.id, required this.course});

  final int id;
  final CourseModel course;

  /// The response shape isn't documented (`docs/student_api.md` §9 covers only
  /// the `POST` body), so both plausible shapes are handled: a row wrapping an
  /// embedded course, or a course payload carrying the entry id alongside it.
  factory WishlistItemModel.fromJson(Map<String, dynamic> json) {
    // Matched as a bare `Map`, not `Map<String, dynamic>`: a freshly decoded
    // body gives the latter, but a cached or re-spread map arrives as
    // `Map<dynamic, dynamic>` and used to fall straight through to the
    // course-less branch — quietly turning the wishlist row itself into the
    // "course", with the entry id standing in for the course id.
    final raw = json['course'] ?? json['Course'] ?? json['courseDetail'];
    final nested = raw is Map ? Map<String, dynamic>.from(raw) : null;
    // An explicit `wishlistId` wins over `id`, and the order matters: on a flat
    // course payload `id` is the *course*, so reading it first pointed
    // `DELETE /wishlists/:id` at the course id and removal deleted the wrong
    // row (or 404'd). Only when no entry id is spelled out is `id` the entry's.
    final explicit = json['wishlistId'] ?? json['wishlist_id'];
    final entryId = explicit is int ? explicit : (json['id'] as int? ?? 0);

    if (nested != null) {
      return WishlistItemModel(
        id: entryId,
        course: CourseModel.fromJson(nested),
      );
    }

    // No embedded course: the row *is* the course payload. When it also
    // carries a `courseId`, that — not the row's own `id` — is the course, and
    // the difference matters: every heart compares `item.course.id` against a
    // course id, and the card navigates to it.
    final courseId = json['courseId'] ?? json['course_id'];
    return WishlistItemModel(
      id: entryId,
      course: CourseModel.fromJson({
        ...json,
        if (courseId is int) 'id': courseId,
      }),
    );
  }
}
