import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// Skeleton placeholder shown while the Home dashboard loads — mirrors the real
/// layout (hero, banner, chips, rails) so the transition doesn't jump.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(
        top: AppConstants.spacingSm,
        bottom: AppConstants.spacingXl,
      ),
      children: [
        const ShimmerBox(height: 168, borderRadius: null),
        const SizedBox(height: AppConstants.spacingLg),
        ShimmerBox(
          height: 160,
          borderRadius: BorderRadius.circular(AppConstants.radius),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 5,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppConstants.spacingSm),
            itemBuilder: (_, _) => ShimmerBox(
              width: 96,
              height: 40,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(width: 180, height: 22),
        const SizedBox(height: AppConstants.spacingMd),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 3,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppConstants.spacingMd),
            itemBuilder: (_, _) => const ShimmerBox(width: 168, height: 200),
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
