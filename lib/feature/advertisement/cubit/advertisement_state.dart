part of 'advertisement_cubit.dart';

enum AdvertisementStatus { initial, loading, success, failure }

class AdvertisementState {
  const AdvertisementState({
    this.status = AdvertisementStatus.initial,
    this.ads = const [],
    this.failure,
  });

  final AdvertisementStatus status;

  /// The whole renderable inventory, in the order the server returned it.
  final List<AdvertisementModel> ads;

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
  /// `courseId`) shows on every course, a pinned one only on its own. See
  /// [AdvertisementModel.targets] for why this can't be a server filter.
  ///
  /// [placement] narrows to a single slot, so a screen can hand its top,
  /// inline and bottom ads to three different points in its layout. Omit it
  /// for every ad on the screen, ordered.
  List<AdvertisementModel> adsFor(
    AdScreen screen, {
    int? courseId,
    AdPlacement? placement,
  }) {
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
    for (final ad in ads) {
      if (!ad.targets(screen, courseId: courseId)) continue;
      final rank = _placementRank(ad.placement);
      if (wanted != null && rank != wanted) continue;
      // Only on course detail does a courseId mean "pinned here". Elsewhere
      // it is just the ad's destination, and sorting on it would reshuffle
      // Home for no reason.
      final isPinned = screen == AdScreen.courseDetail && ad.courseId != null;
      (isPinned ? pinned : global)[rank]!.add(ad);
    }
    return [
      for (var rank = 0; rank <= 2; rank++) ...[
        ...pinned[rank]!,
        ...global[rank]!,
      ],
    ];
  }

  /// Unknown placements sort with `inline` — the middle of the page is the
  /// least surprising home for something we can't place.
  static int _placementRank(AdPlacement placement) => switch (placement) {
    AdPlacement.top => 0,
    AdPlacement.inline => 1,
    AdPlacement.unknown => 1,
    AdPlacement.bottom => 2,
  };

  AdvertisementState copyWith({
    AdvertisementStatus? status,
    List<AdvertisementModel>? ads,
    Failure? failure,
  }) {
    return AdvertisementState(
      status: status ?? this.status,
      ads: ads ?? this.ads,
      failure: failure ?? this.failure,
    );
  }
}
