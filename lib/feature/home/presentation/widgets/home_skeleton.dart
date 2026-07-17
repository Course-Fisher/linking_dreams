import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// Skeleton placeholder shown while the Home dashboard loads — mirrors the real
/// layout (hero, banner, chips, rails) so the transition doesn't jump.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.only(
        top: AppConstants.spacingSm,
        bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        // Welcome header (avatar + greeting lines).
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShimmerBox(
              width: 48,
              height: 48,
              borderRadius: BorderRadius.circular(24),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBox(width: 140, height: 20),
                  SizedBox(height: 8),
                  ShimmerBox(width: 200, height: 14),
                  SizedBox(height: 8),
                  ShimmerBox(width: 160, height: 14),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingLg),
        ShimmerBox(
          height: 180,
          borderRadius: BorderRadius.circular(AppConstants.radiusImage),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(width: 240, height: 30),
        const SizedBox(height: AppConstants.spacingSm),
        const ShimmerBox(width: 260, height: 16),
        const SizedBox(height: AppConstants.spacingLg),
        ShimmerBox(
          height: 48,
          borderRadius: BorderRadius.circular(AppConstants.radius),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(width: 140, height: 22),
        const SizedBox(height: AppConstants.spacingMd),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 5,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppConstants.spacingSm),
            itemBuilder: (_, _) => ShimmerBox(
              width: 110,
              height: 40,
              borderRadius: BorderRadius.circular(AppConstants.radius),
            ),
          ),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(width: 180, height: 22),
        const SizedBox(height: AppConstants.spacingMd),
        SizedBox(
          height: 240,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 3,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppConstants.spacingMd),
            itemBuilder: (_, _) => const ShimmerBox(width: 172, height: 240),
          ),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(width: 160, height: 22),
        const SizedBox(height: AppConstants.spacingMd),
        SizedBox(
          height: 300,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 2,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppConstants.spacingMd),
            itemBuilder: (_, _) => const ShimmerBox(width: 300, height: 300),
          ),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(width: 140, height: 22),
        const SizedBox(height: AppConstants.spacingMd),
        for (var i = 0; i < 3; i++) ...[
          const ShimmerBox(height: 80),
          const SizedBox(height: AppConstants.spacingMd),
        ],
      ],
    );
  }
}
