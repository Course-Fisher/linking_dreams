import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'advertisement_state.dart';

/// Owns the promo inventory, app-wide.
///
/// Two fetches, because one filtered request can't be trusted to be complete:
///
///  * [load] takes the **unfiltered** inventory. It is the baseline every
///    screen selects from, and the reason a mis-guessed filter token can never
///    cost an ad.
///  * [loadForScreen] adds `?screen=<token>` when a screen that wants its own
///    answer opens — course detail does. That query is the server's own
///    statement of what is published for that screen, including rows added
///    after the inventory was cached, but the server matches the token
///    literally while the admin panel writes it free-form, so it can come back
///    short. Both are kept and [AdvertisementState.adsFor] merges them.
///
/// Registered as a lazy singleton, like [WishlistCubit]. Both `ensureLoaded*`
/// methods are no-ops once loaded and fresh, so they're safe to call from
/// `build`.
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
  /// for it re-checks. Applies per screen too.
  ///
  /// Without this the ads were whatever the app fetched at launch, for as long
  /// as the process lived — a campaign could end mid-session and keep showing.
  /// A window rather than a fetch per visit: opening five course pages in a
  /// minute is the same handful of rows five times.
  static const Duration freshFor = Duration(minutes: 10);

  int _autoAttempts = 0;

  /// When the last attempt *finished* — success or a handled failure. Both
  /// count, so a backend that is down is retried on the same schedule rather
  /// than on every build.
  DateTime? _lastAttempt;

  /// The same, per screen, plus the screens currently in flight. The in-flight
  /// set is what keeps a course page's three ad slots — which all call
  /// [ensureLoadedForScreen] in the same frame — to one request.
  final Map<AdScreen, DateTime> _screenAttempt = {};
  final Set<AdScreen> _screenLoading = {};

  bool get _isStale => _stale(_lastAttempt);

  bool _stale(DateTime? at) => at == null || _now().difference(at) >= freshFor;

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

  /// What a course-detail page calls: the shared inventory and this screen's
  /// own `?screen=` slice, together.
  ///
  /// Both halves are individually throttled by [freshFor], so the three slots
  /// on one page cost at most one request each per window, and every course
  /// page opened inside that window costs none — the answer to
  /// `?screen=course-detail` is the same for all of them.
  Future<void> ensureLoadedForScreen(AdScreen screen) async {
    await Future.wait([ensureLoaded(), _ensureScreen(screen)]);
  }

  Future<void> _ensureScreen(AdScreen screen) async {
    if (screen.queryToken == null) return;
    if (_screenLoading.contains(screen)) return;
    if (!_stale(_screenAttempt[screen])) return;
    await loadForScreen(screen);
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

  /// `GET /advertisements?screen=<token>` — the server's own answer for one
  /// screen.
  ///
  /// Deliberately does **not** touch [AdvertisementState.status]: that field
  /// describes the shared inventory, and flipping it to `loading` here would
  /// make every other screen's strip think its own data was in flight.
  ///
  /// A failure is swallowed. The screen still has the unfiltered inventory,
  /// and a missing ad is the advertiser's problem, not the student's — this is
  /// the one section in the app with no error state. The attempt is still
  /// stamped, so a backend that is down is retried on the [freshFor] schedule
  /// rather than on every rebuild.
  Future<void> loadForScreen(AdScreen screen) async {
    final token = screen.queryToken;
    if (token == null || !_screenLoading.add(screen)) return;
    try {
      final collected = <AdvertisementModel>[];
      var failed = false;

      for (var page = 1; page <= _maxPages; page++) {
        final result = await _service.fetchAdvertisements(
          page: page,
          limit: _pageSize,
          screen: token,
        );

        var done = true;
        switch (result) {
          case Success(:final data):
            collected.addAll(data.items);
            done = !data.hasMore || data.items.isEmpty;
          case ResultFailure(:final failure):
            failed = collected.isEmpty;
            AppLogger.e(
              'Could not load ads for screen "$token"',
              error: failure.displayMessage,
              name: 'ADS',
            );
        }
        if (done) break;
      }

      _screenAttempt[screen] = _now();
      if (isClosed) return;
      // Nothing came back at all: keep the previous slice rather than
      // replacing working ads with an empty list over one dropped request.
      if (failed && state.screenAds.containsKey(screen)) return;

      safeEmit(
        state.copyWith(
          screenAds: {
            ...state.screenAds,
            screen: failed ? const [] : _renderable(collected),
          },
        ),
      );
    } finally {
      _screenLoading.remove(screen);
    }
  }

  /// Ads with nothing to draw are dropped here rather than in every widget —
  /// an entry with no image and no title renders as an empty grey box.
  ///
  /// Also de-duplicated by id: paging is not transactional, so an ad inserted
  /// while the client is between pages can arrive on both, and the same promo
  /// twice in one carousel is a visible bug. First occurrence wins, which
  /// keeps the server's ordering.
  List<AdvertisementModel> _renderable(List<AdvertisementModel> ads) {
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
    return kept;
  }

  AdvertisementState _loaded(List<AdvertisementModel> ads) {
    _autoAttempts = 0;
    _lastAttempt = _now();
    return AdvertisementState(
      status: AdvertisementStatus.success,
      ads: _renderable(ads),
      // Preserved: the per-screen slices are a separate fetch and an inventory
      // refresh has no reason to throw them away.
      screenAds: state.screenAds,
    );
  }
}
