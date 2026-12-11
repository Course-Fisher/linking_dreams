part of 'advertisement_cubit.dart';

enum AdvertisementStatus { initial, loading, success, failure }

class AdvertisementState {
  const AdvertisementState({
    this.status = AdvertisementStatus.initial,
    this.ads = const [],
    this.screenAds = const {},
    this.failure,
  });

  final AdvertisementStatus status;

  /// The whole renderable inventory, in the order the server returned it.
  final List<AdvertisementModel> ads;

  /// What the server returned for `?screen=<token>`, keyed by the screen that
  /// asked. Filled by [AdvertisementCubit.ensureLoadedForScreen] when a course
  /// page opens.
  ///
  /// This is *additive* to [ads], never a replacement. The server matches the
  /// token literally while the admin panel writes it free-form, so a filtered
  /// response can legitimately come back short — reading it alone would be
  /// trusting a guessed spelling. An entry present but empty means "asked,
  /// nothing under that token", which is still worth remembering so the page
  /// doesn't ask again.
  final Map<AdScreen, List<AdvertisementModel>> screenAds;

  final Failure? failure;

  /// True only while the very first load is in flight. A retry that already
  /// has ads keeps showing them rather than flashing back to a skeleton.
  bool get isFirstLoad =>
      ads.isEmpty &&
      (status == AdvertisementStatus.initial ||
          status == AdvertisementStatus.loading);

  /// The ads belonging on [screen], ordered so `top` comes before `inline`
  /// before `bottom` — the server sends no ordering field, and an inventory
  /// that renders in arrival order would put a footer promo above a header
  /// one. Ties keep the server's order.
  ///
  /// [courseId] is required for [AdScreen.courseDetail]: a global ad (null
  /// `courseId`) shows on every course, a pinned one only on its own. That is
  /// decided here rather than by the API's `courseId` filter, which is an
  /// exact match and drops the globals — see [AdvertisementModel.targets].
  ///
  /// [placement] narrows to a single slot, so a screen can hand its top,
  /// inline and bottom ads to three different points in its layout. Omit it
  /// for every ad on the screen, ordered.
  ///
  /// Popups are never returned here — they aren't drawn in a slot; see
  /// [popupFor]. [now] drops ads whose run window has closed since they were
  /// fetched.
  List<AdvertisementModel> adsFor(
    AdScreen screen, {
    int? courseId,
    AdPlacement? placement,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    // Bucketed rather than sorted: `List.sort` is not guaranteed stable in
    // Dart, so two `top` ads could swap places between rebuilds — a promo
    // carousel that reshuffles itself as you look at it.
    final wanted = placement == null ? null : _placementRank(placement);
    // Two lanes per bucket so an ad pinned to *this* course outranks a global
    // one. It only shows here, the global one shows everywhere, and callers
    // cap the slot — without this the more relevant ad is the one that gets
    // cut.
    final pinned = <int, List<AdvertisementModel>>{0: [], 1: [], 2: []};
    final global = <int, List<AdvertisementModel>>{0: [], 1: [], 2: []};
    for (final ad in _candidates(screen)) {
      if (ad.type == AdType.popup) continue;
      if (!ad.isRunningAt(at)) continue;
      if (!ad.targets(screen, courseId: courseId)) continue;
      final rank = _placementRank(ad.placement);
      if (wanted != null && rank != wanted) continue;
      // Only on course detail does a courseId mean "pinned here". Elsewhere
      // it is just the ad's destination, and sorting on it would reshuffle
      // Home for no reason.
      final isPinned =
          screen == AdScreen.courseDetail &&
          (ad.courseId != null || ad.placement == AdPlacement.course);
      (isPinned ? pinned : global)[rank]!.add(ad);
    }
    return [
      for (var rank = 0; rank <= 2; rank++) ...[
        ...pinned[rank]!,
        ...global[rank]!,
      ],
    ];
  }

  /// Everything that could belong on [screen], from both sources: that
  /// screen's own `?screen=` response followed by the shared inventory,
  /// de-duplicated by id.
  ///
  /// The two overlap by design — every targeted row is in the unfiltered
  /// inventory too — and the same promo twice in one carousel is a visible
  /// bug. The targeted rows come first so the freshest answer sets the order.
  Iterable<AdvertisementModel> _candidates(AdScreen screen) {
    final targeted = screenAds[screen];
    if (targeted == null || targeted.isEmpty) return ads;
    final seen = <int>{};
    return [
      for (final ad in [...targeted, ...ads])
        if (seen.add(ad.id)) ad,
    ];
  }

  /// Unknown placements sort with `inline` — the middle of the page is the
  /// least surprising home for something we can't place.
  /// The popup ads due on [screen], pinned-to-this-course first. Which one
  /// actually shows (and whether, given its frequency) is the popup host's
  /// call.
  List<AdvertisementModel> popupsFor(
    AdScreen screen, {
    int? courseId,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final popups = [
      for (final ad in _candidates(screen))
        if (ad.type == AdType.popup &&
            ad.isRunningAt(at) &&
            ad.targets(screen, courseId: courseId))
          ad,
    ];
    return [
      ...popups.where((a) => a.courseId != null),
      ...popups.where((a) => a.courseId == null),
    ];
  }

  /// `course` placement belongs to the top slot of its course's page.
  static int _placementRank(AdPlacement placement) => switch (placement) {
    AdPlacement.top || AdPlacement.course => 0,
    AdPlacement.inline => 1,
    AdPlacement.unknown => 1,
    AdPlacement.bottom => 2,
  };

  AdvertisementState copyWith({
    AdvertisementStatus? status,
    List<AdvertisementModel>? ads,
    Map<AdScreen, List<AdvertisementModel>>? screenAds,
    Failure? failure,
  }) {
    return AdvertisementState(
      status: status ?? this.status,
      ads: ads ?? this.ads,
      screenAds: screenAds ?? this.screenAds,
      failure: failure ?? this.failure,
    );
  }
}
