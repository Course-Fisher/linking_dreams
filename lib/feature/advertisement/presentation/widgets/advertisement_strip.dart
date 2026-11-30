import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import 'advertisement_card.dart';

/// The promo slot for one screen: every ad targeting [screen], paged if there
/// is more than one.
///
/// Renders **nothing at all** when there are no ads for this screen, when the
/// inventory failed to load, or while it is still loading. That is deliberate
/// and is the one place this feature differs from every other section in the
/// app: a missing course rail is a problem worth showing the user a retry for,
/// whereas a missing ad is only ever the advertiser's problem. A skeleton or
/// an error card here would spend the user's attention and screen space on
/// something that was never theirs to care about.
///
/// Requires an [AdvertisementCubit] above it in the tree.
class AdvertisementStrip extends StatelessWidget {
  const AdvertisementStrip({
    super.key,
    required this.screen,
    this.courseId,
    this.placement,
    this.height = 180,
    this.maxAds = 3,
    this.padding = const EdgeInsets.only(top: AppConstants.spacingLg),
  });

  final AdScreen screen;

  /// Narrows to one slot so a screen can place its top, inline and bottom ads
  /// separately. Null takes every ad on the screen.
  final AdPlacement? placement;

  /// Required for [AdScreen.courseDetail] — a global ad shows on every course,
  /// a pinned one only on its own.
  final int? courseId;

  /// Matches `BannerCarousel`'s slot so the two sit flush when both have
  /// content.
  final double height;

  /// A hard ceiling on one slot. The inventory is unbounded and nothing stops
  /// an admin loading twenty ads onto one screen; past a handful a carousel
  /// stops being browsable and starts being a wall. Extras are dropped, not
  /// deferred.
  final int maxAds;

  /// Applied **only when there are ads to draw**, so an empty slot leaves no
  /// gap behind it. Every other self-hiding section on these screens keeps its
  /// spacing inside itself for the same reason.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    // Bound to the singleton directly rather than looked up through the tree.
    // Ads are dropped into screens that live on both sides of the tab shell,
    // and a forgotten provider would be a ProviderNotFoundException in front
    // of a user rather than a missing ad. (Same precedent as `_WelcomeHeader`
    // binding AuthCubit via the locator.)
    final cubit = locator<AdvertisementCubit>();
    // A course page asks the server for `?screen=course-detail` as well as
    // reading the shared inventory, so an ad published after the inventory was
    // cached still shows up. Both halves are throttled, so the three slots on
    // one page share one pair of requests and the next course page costs none.
    if (screen == AdScreen.courseDetail) {
      cubit.ensureLoadedForScreen(screen);
    } else {
      cubit.ensureLoaded();
    }

    return BlocBuilder<AdvertisementCubit, AdvertisementState>(
      bloc: cubit,
      // Only rebuild when the ads for *this* screen actually change — every
      // course-detail page in the stack listens to the same singleton.
      buildWhen: (previous, current) =>
          !_sameIds(previous._select(this), current._select(this)),
      builder: (context, state) {
        final ads = state._select(this);
        if (ads.isEmpty) return const SizedBox.shrink();

        // Each type draws its own way: notice bars, then the image banners,
        // then inline cards.
        final notices = [
          for (final ad in ads)
            if (ad.type == AdType.announcement) ad,
        ];
        final cards = [
          for (final ad in ads)
            if (ad.type == AdType.inline) ad,
        ];
        final banners = [
          for (final ad in ads)
            if (ad.type != AdType.announcement && ad.type != AdType.inline) ad,
        ];

        return Padding(
          padding: padding,
          child: FadeSlideIn(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, ad) in notices.indexed) ...[
                  if (i > 0) const SizedBox(height: AppConstants.spacingSm),
                  AdvertisementAnnouncementBar(ad: ad),
                ],
                if (banners.isNotEmpty) ...[
                  if (notices.isNotEmpty)
                    const SizedBox(height: AppConstants.spacingMd),
                  // One ad is not a carousel: no dots, no auto-advance, and
                  // no PageView to swipe uselessly against.
                  banners.length == 1
                      ? SizedBox(
                          height: height,
                          child: AdvertisementCard(ad: banners.single),
                        )
                      : PromoCarousel(
                          itemCount: banners.length,
                          height: height,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: AdvertisementCard(ad: banners[index]),
                          ),
                        ),
                ],
                for (final (i, ad) in cards.indexed) ...[
                  if (i > 0 || notices.isNotEmpty || banners.isNotEmpty)
                    const SizedBox(height: AppConstants.spacingMd),
                  AdvertisementInlineCard(ad: ad),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  static bool _sameIds(List<AdvertisementModel> a, List<AdvertisementModel> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }
}

extension on AdvertisementState {
  /// The exact list [strip] will draw — used by both `buildWhen` and the
  /// builder so the two can never disagree about what changed.
  List<AdvertisementModel> _select(AdvertisementStrip strip) {
    final selected = adsFor(
      strip.screen,
      courseId: strip.courseId,
      placement: strip.placement,
    );
    return selected.length <= strip.maxAds
        ? selected
        : selected.take(strip.maxAds).toList();
  }
}
