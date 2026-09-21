import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class AdvertisementService {
  /// `GET /advertisements` — one page of the promo inventory.
  ///
  /// Deliberately takes no `screen` / `courseId` filter. The server's
  /// `courseId` filter is an exact match, so `?courseId=42` returns *only* ads
  /// pinned to course 42 and silently drops every global (`courseId: null`)
  /// one; and the `screen` token the admin panel writes for course detail is
  /// unknowable from the public API. Both are matched client-side instead —
  /// see [AdvertisementModel.targets].
  ///
  /// `limit` is capped at 100 server-side; anything higher is a `400`.
  Future<Result<AdvertisementPage>> fetchAdvertisements({
    int page = 1,
    int limit = 100,
  });

  /// `GET /advertisements/:id`. Returns the same shape as a list item — there
  /// is no richer detail payload.
  Future<Result<AdvertisementModel>> fetchAdvertisement(int id);
}
