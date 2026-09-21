import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'advertisement_state.dart';

/// Owns the whole promo inventory, app-wide.
///
/// One cubit rather than a section on each screen's state, for two reasons:
///
///  * **The server can't answer the question we actually have.** Its
///    `courseId` filter is an exact match, so `?courseId=42` drops every
///    global ad; and the `screen` token the admin panel writes for course
///    detail can't be learned from the public API. Both have to be matched
///    client-side, so the client needs the inventory, not a filtered slice.
///  * The inventory is tiny and identical for every screen, so fetching it
///    once and serving Home and every course-detail page from memory beats one
///    request per screen.
///
/// Registered as a lazy singleton, like [WishlistCubit]. [ensureLoaded] is a
/// no-op once loaded, so it's safe to call from `build`.
class AdvertisementCubit extends AppCubit<AdvertisementState> {
  AdvertisementCubit(this._service, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now,
      super(const AdvertisementState());

  final AdvertisementService _service;

  /// Injectable so the staleness window can be tested without waiting.
  final DateTime Function() _now;

  /// `limit` is capped at 100 server-side. Two pages is 200 ads — far beyond
  /// any realistic inventory, and the bound is what stops a backend that
  /// always returns `hasMore: true` from looping forever.
  static const int _pageSize = 100;
  static const int _maxPages = 3;

  /// How many times a failed load may be retried automatically. This is called
  /// from `build`, and every course-detail page the user opens is another
  /// build — without a bound, a backend that is down turns into one failed
  /// request per screen for the whole session. After this, only an explicit
  /// [load] (pull-to-refresh) tries again.
  static const int _maxAutoRetries = 2;

  /// How long a fetched inventory is trusted before the next screen that asks
  /// for it re-checks.
  ///
  /// Without this the ads were whatever the app fetched at launch, for as long
  /// as the process lived — a campaign could end mid-session and keep showing.
  /// A window rather than a per-screen fetch: the inventory is identical for
  /// every screen, so re-fetching on each course page would be one request per
  /// course view for the same handful of rows.
  static const Duration freshFor = Duration(minutes: 10);

  int _autoAttempts = 0;

  /// When the last attempt *finished* — success or a handled failure. Both
  /// count, so a backend that is down is retried on the same schedule rather
  /// than on every build.
  DateTime? _lastAttempt;

  bool get _isStale {
    final at = _lastAttempt;
    return at == null || _now().difference(at) >= freshFor;
  }

  /// Loads the inventory, or re-checks it if what we have has gone stale.
  /// Safe to call from `build`: a load in flight is a no-op, a fresh one is a
  /// no-op, and a failed one is retried only [_maxAutoRetries] times.
  Future<void> ensureLoaded() async {
    if (state.status == AdvertisementStatus.loading) return;

    if (state.status == AdvertisementStatus.success) {
      // Already have ads; only go back to the network once they age out.
      if (!_isStale) return;
      await load();
      return;
    }

    if (_autoAttempts >= _maxAutoRetries) return;
    _autoAttempts++;
    await load();
  }

  /// Fetches unconditionally — pull-to-refresh, and the escape hatch once
  /// [ensureLoaded] has given up.
  Future<void> load() async {
    emit(state.copyWith(status: AdvertisementStatus.loading));

    final collected = <AdvertisementModel>[];
    for (var page = 1; page <= _maxPages; page++) {
      final result = await _service.fetchAdvertisements(
        page: page,
        limit: _pageSize,
      );

      switch (result) {
        case Success(:final data):
          collected.addAll(data.items);
          if (!data.hasMore || data.items.isEmpty) {
            return safeEmit(_loaded(collected));
          }
        case ResultFailure(:final failure):
          // Whatever earlier pages we did get is still worth showing — only a
          // completely empty haul counts as a failed section.
          if (collected.isNotEmpty) return safeEmit(_loaded(collected));
          _lastAttempt = _now();
          // A *refresh* that fails must not pull ads off a screen that is
          // already showing them. Keep what we have and re-check after the
          // window, rather than blanking the slot over a dropped request.
          if (state.ads.isNotEmpty) {
            return safeEmit(
              state.copyWith(status: AdvertisementStatus.success),
            );
          }
          return safeEmit(
            state.copyWith(
              status: AdvertisementStatus.failure,
              failure: failure,
            ),
          );
      }
    }
    safeEmit(_loaded(collected));
  }

  /// Ads with nothing to draw are dropped here rather than in every widget —
  /// an entry with no image and no title renders as an empty grey box.
  ///
  /// Also de-duplicated by id: paging is not transactional, so an ad inserted
  /// while the client is between pages can arrive on both, and the same promo
  /// twice in one carousel is a visible bug. First occurrence wins, which
  /// keeps the server's ordering.
  AdvertisementState _loaded(List<AdvertisementModel> ads) {
    final seen = <int>{};
    final kept = <AdvertisementModel>[];
    var dropped = 0;
    for (final ad in ads) {
      if (!ad.isRenderable) {
        dropped++;
        continue;
      }
      if (seen.add(ad.id)) kept.add(ad);
    }
    if (dropped > 0) {
      // An ad the admin published but nobody can see is worth a line in the
      // log — otherwise it is invisible at both ends.
      AppLogger.i(
        'Dropped $dropped advertisement(s) with no id, image or title',
        name: 'ADS',
      );
    }
    _autoAttempts = 0;
    _lastAttempt = _now();
    return AdvertisementState(status: AdvertisementStatus.success, ads: kept);
  }
}
