import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class WishlistService {
  /// `GET /wishlists` — the signed-in student's saved courses.
  Future<Result<List<WishlistItemModel>>> fetchWishlist({
    int page = 1,
    int limit = 20,
  });

  /// `POST /wishlists` — add a course. Returns the created wishlist entry.
  Future<Result<WishlistItemModel>> addToWishlist(int courseId);

  /// `DELETE /wishlists/:id` — remove a wishlist entry by its entry id.
  Future<Result<void>> removeFromWishlist(int wishlistId);
}
