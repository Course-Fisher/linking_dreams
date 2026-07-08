import '../../../core/index.dart';
import '../models/index.dart';
import 'wishlist_service.dart';

class WishlistServiceImpl implements WishlistService {
  const WishlistServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<WishlistItemModel>>> fetchWishlist({
    int page = 1,
    int limit = 20,
  }) {
    return _apiClient.get<List<WishlistItemModel>>(
      ApiEndpoints.wishlists,
      queryParameters: {'page': page, 'limit': limit},
      parser: (json) => parseJsonList(json, WishlistItemModel.fromJson),
    );
  }

  @override
  Future<Result<WishlistItemModel>> addToWishlist(int courseId) {
    return _apiClient.post<WishlistItemModel>(
      ApiEndpoints.wishlists,
      data: {'courseId': courseId},
      parser: (json) =>
          WishlistItemModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<void>> removeFromWishlist(int wishlistId) {
    return _apiClient.delete<void>(
      ApiEndpoints.wishlistItem(wishlistId),
      parser: (_) {},
    );
  }
}
