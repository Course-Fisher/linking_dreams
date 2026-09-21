import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// Full-width carousel for `HomeData.banners` — the editorial promo slot, as
/// opposed to the paid one next to it (`AdvertisementStrip`).
///
/// Paging, auto-advance and the dot indicators come from [PromoCarousel] so
/// the two strips stay identical in behaviour; this owns only what a banner
/// page looks like.
class BannerCarousel extends StatelessWidget {
  const BannerCarousel({super.key, required this.banners});

  final List<BannerModel> banners;

  /// Opens a banner's [url] in the external browser, with a fallback message
  /// if the platform can't handle it.
  Future<void> _openBanner(BuildContext context, String url) async {
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar('Could not open this link');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PromoCarousel(
      itemCount: banners.length,
      height: 180,
      itemBuilder: (context, index) {
        final banner = banners[index];
        final title = banner.title;
        final hasTitle = title != null && title.isNotEmpty;
        final link = banner.link;
        final hasLink = link != null && link.trim().isNotEmpty;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: GestureDetector(
            onTap: hasLink ? () => _openBanner(context, link) : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppConstants.radiusImage),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AdaptiveImage(
                    imageUrl: banner.imageUrl,
                    width: double.infinity,
                    borderRadius: BorderRadius.zero,
                    loadingBuilder: (_) => const _BannerLoading(),
                    placeholderBuilder: (_) =>
                        _BannerFallback(title: banner.title),
                    errorBuilder: (_, _) =>
                        _BannerFallback(title: banner.title),
                  ),
                  if (hasTitle) ...[
                    // Bottom-up scrim so the headline stays legible on any
                    // image without a boxy background behind it.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.4, 1.0],
                          colors: [Colors.transparent, Color(0xCC000000)],
                        ),
                      ),
                    ),
                    Positioned(
                      left: AppConstants.spacingMd,
                      right: AppConstants.spacingMd,
                      bottom: AppConstants.spacingMd,
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 8),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BannerFallback extends StatelessWidget {
  const _BannerFallback({this.title});

  final String? title;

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
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      child: Text(
        title ?? AppConstants.appName,
        textAlign: TextAlign.center,
        style: context.textTheme.titleMedium?.copyWith(
          color: colors.onPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BannerLoading extends StatelessWidget {
  const _BannerLoading();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colors.surfaceContainerHigh,
      child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}
