import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class AdvertisementService {
  /// `GET /advertisements` — one page of the promo inventory.
  ///
  /// [screen] is the only filter sent, and only when non-null (an empty string
  /// is a *value* to this API, not an absent filter). It narrows the response
  /// on the server to the rows whose `screen` matches **exactly** that token,
  /// so it is a way to ask "what is published for this screen" — never a
  /// substitute for the unfiltered inventory:
  ///
  ///  * the match is literal, and the token an admin writes is free-form
  ///    (`course_detail`, `courseDetail`, `Course Detail` are all possible
  ///    while the query only asks for one of them), so a filtered response can
  ///    legitimately come back short;
  ///  * screen matching therefore stays client-side too, in
  ///    [AdvertisementModel.targets], over the tolerant normaliser.
  ///
  /// `courseId` is deliberately absent: it is an exact match that returns only
  /// the ads pinned to that course and drops every global one, which is the
  /// opposite of what a course page needs. Pinned-vs-global is decided in
  /// [AdvertisementModel.targets].
  ///
  /// `isPublished` is deliberately absent too: the server accepts it and
  /// returns the same rows for `true` and `false`, so sending it only implies
  /// a guarantee that isn't there.
  ///
  /// `limit` is capped at 100 server-side; anything higher is a `400`.
  Future<Result<AdvertisementPage>> fetchAdvertisements({
    int page = 1,
    int limit = 100,
    String? screen,
  });

  /// `GET /advertisements/:id`. Returns the same shape as a list item — there
  /// is no richer detail payload.
  Future<Result<AdvertisementModel>> fetchAdvertisement(int id);
}
