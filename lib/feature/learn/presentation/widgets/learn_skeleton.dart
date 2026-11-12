import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// Skeleton shown while the learn screen's initial data loads — mirrors the
/// day strip (a large centred circle between resting ones), the class hero
/// card, the sub-tab bar and the first rows, so the swap from loading to
/// content doesn't jump.
///
/// Everything below the strip is clipped rather than laid out at full height:
/// a landscape phone has room for the top of the placeholder and no more, the
/// same as it would for the page itself.
class LearnSkeleton extends StatelessWidget {
  const LearnSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StripSkeleton(),
        Expanded(
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppConstants.spacingMd,
                    AppConstants.spacingMd,
                    AppConstants.spacingMd,
                    AppConstants.spacingXs,
                  ),
                  child: _HeroSkeleton(),
                ),
                Container(
                  height: kTextTabBarHeight,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: colors.outlineVariant,
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ShimmerBox(width: 44, height: 14),
                      SizedBox(width: AppConstants.spacingLg),
                      ShimmerBox(width: 64, height: 14),
                      SizedBox(width: AppConstants.spacingLg),
                      ShimmerBox(width: 72, height: 14),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppConstants.spacingLg,
                    AppConstants.spacingMd,
                    AppConstants.spacingLg,
                    AppConstants.spacingXl,
                  ),
                  child: Column(
                    children: [
                      ShimmerBox(height: 76),
                      SizedBox(height: AppConstants.spacingSm),
                      ShimmerBox(height: 76),
                      SizedBox(height: AppConstants.spacingSm),
                      ShimmerBox(height: 76),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The day strip's silhouette: a selected 64pt circle centred between resting
/// 40pt ones, the outer pair faded like the real strip's edges. Same height
/// as the strip, so the hero below lands where it will stay.
class _StripSkeleton extends StatelessWidget {
  const _StripSkeleton();

  static Widget _circle(double size) => ShimmerBox(
    width: size,
    height: size,
    borderRadius: BorderRadius.circular(size / 2),
  );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(
      width: AppConstants.spacingMd + AppConstants.spacingXs,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.colors.outlineVariant, width: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(
          top: AppConstants.spacingSm,
          bottom: AppConstants.spacingSm + AppConstants.spacingXs,
        ),
        // Laid out at its own width and clipped, so the narrowest phone
        // trims the faded outer circles instead of overflowing.
        child: ClipRect(
          child: SizedBox(
            height: 64,
            child: OverflowBox(
              maxWidth: double.infinity,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(opacity: 0.45, child: _circle(40)),
                  gap,
                  _circle(40),
                  gap,
                  _circle(64),
                  gap,
                  _circle(40),
                  gap,
                  Opacity(opacity: 0.45, child: _circle(40)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The class hero card: badge row, two-line title, a line of brief, the
/// class-time panel and the action button, inside the card's own outline.
class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();

  static Widget _line(double widthFactor, double height) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: widthFactor,
      child: ShimmerBox(height: height),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppConstants.radius + 8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              ShimmerBox(width: 36, height: 18),
              SizedBox(width: AppConstants.spacingSm),
              ShimmerBox(width: 64, height: 18),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSm + 2),
          _line(0.85, 18),
          const SizedBox(height: 6),
          _line(0.55, 18),
          const SizedBox(height: AppConstants.spacingSm),
          _line(0.95, 12),
          const SizedBox(height: AppConstants.spacingSm + 2),
          ShimmerBox(
            height: 46,
            borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          const ShimmerBox(height: 46),
        ],
      ),
    );
  }
}
