import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

/// One promotional unit: the creative, a "Sponsored" disclosure, and the
/// title over a scrim when there is one.
///
/// Tapping opens the ad's own page (`/advertisements/:id`) rather than firing
/// straight off to the advertiser. The outbound link lives behind one more
/// deliberate tap there, which is both what the detail endpoint is for and the
/// honest way to hand someone off to a third-party site.
class AdvertisementCard extends StatelessWidget {
  const AdvertisementCard({super.key, required this.ad, this.aspectRatio});

  final AdvertisementModel ad;

  /// Null lets the parent size it (the strip gives it a fixed height).
  final double? aspectRatio;

  /// Creatives are landscape — the live one is 1408×768. 16/9 crops that by
  /// about 3% at the sides, which is far better than the letterboxing or the
  /// heavy vertical crop a squarer box would give.
  static const double defaultAspectRatio = 16 / 9;

  @override
  Widget build(BuildContext context) {
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(AppConstants.radiusImage),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AdaptiveImage(
            imageUrl: ad.imageUrl,
            width: double.infinity,
            fit: BoxFit.cover,
            borderRadius: BorderRadius.zero,
            semanticLabel: ad.title.isEmpty ? 'Advertisement' : ad.title,
            loadingBuilder: (_) => const _CreativeLoading(),
            // An ad whose creative is missing or 404s still has a title worth
            // showing — falling back to a branded panel keeps the slot from
            // becoming a grey hole.
            placeholderBuilder: (_) => _CreativeFallback(title: ad.title),
            errorBuilder: (_, _) => _CreativeFallback(title: ad.title),
          ),
          if (ad.title.isNotEmpty && ad.hasImage) ...[
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.45, 1.0],
                  colors: [Colors.transparent, Color(0xCC000000)],
                ),
              ),
            ),
            Positioned(
              left: AppConstants.spacingMd,
              right: AppConstants.spacingMd,
              bottom: AppConstants.spacingMd,
              child: Text(
                ad.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
                ),
              ),
            ),
          ],
          const Positioned(
            top: AppConstants.spacingSm,
            left: AppConstants.spacingSm,
            child: SponsoredTag(),
          ),
        ],
      ),
    );

    final ratio = aspectRatio;
    return Semantics(
      button: true,
      label: 'Sponsored: ${ad.title.isEmpty ? 'advertisement' : ad.title}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => openAdvertisement(context, ad),
        borderRadius: BorderRadius.circular(AppConstants.radiusImage),
        child: ratio == null
            ? image
            : AspectRatio(aspectRatio: ratio, child: image),
      ),
    );
  }
}

/// Pushes the ad's detail page. Shared so every entry point routes the same
/// way and the route name lives in one place.
///
/// The tapped [ad] rides along as the route's `extra` seed: the detail
/// endpoint returns the identical object, so the page has everything it needs
/// to paint before the request even goes out.
void openAdvertisement(BuildContext context, AdvertisementModel ad) =>
    context.pushNamed(
      AppRoutes.advertisementDetail,
      pathParameters: {'id': '${ad.id}'},
      extra: ad,
    );

/// The disclosure. Paid placement has to be labelled as such — a promo that
/// reads as editorial content is the thing that costs a marketplace trust.
///
/// **Never brand this pink.** `colors.primary` is Course Fisher's own voice;
/// lending it to a third-party placement tells the user the app vouches for
/// whatever is on the other side of the link. Neutral on themed surfaces,
/// white-on-scrim over artwork.
class SponsoredTag extends StatelessWidget {
  const SponsoredTag({super.key, this.onLight = false});

  /// Set when the tag sits on a themed surface rather than over a photo.
  final bool onLight;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: onLight
            ? colors.surfaceContainerHigh
            : Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        'Sponsored',
        style: context.textTheme.labelSmall?.copyWith(
          color: onLight ? colors.onSurfaceVariant : Colors.white,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _CreativeFallback extends StatelessWidget {
  const _CreativeFallback({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primary, colors.primaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      child: Text(
        title.isEmpty ? AppConstants.appName : title,
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.titleMedium?.copyWith(
          color: colors.onPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CreativeLoading extends StatelessWidget {
  const _CreativeLoading();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.surfaceContainerHigh,
    child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
  );
}
