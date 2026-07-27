import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// Skeleton shown while the learn screen's initial data loads — mirrors the
/// pinned player + mode toggle + item header + tab layout so the swap from
/// loading to content doesn't jump.
class LearnSkeleton extends StatelessWidget {
  const LearnSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AspectRatio(
          aspectRatio: 16 / 9,
          child: ShimmerBox(borderRadius: BorderRadius.zero),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spacingMd,
            AppConstants.spacingSm,
            AppConstants.spacingMd,
            AppConstants.spacingXs,
          ),
          child: ShimmerBox(
            height: 46,
            borderRadius: BorderRadius.circular(AppConstants.radius * 2 + 4),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spacingLg,
            AppConstants.spacingMd,
            AppConstants.spacingLg,
            AppConstants.spacingSm,
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerBox(width: 220, height: 20),
              SizedBox(height: AppConstants.spacingSm),
              ShimmerBox(width: 120, height: 14),
              SizedBox(height: AppConstants.spacingMd),
              ShimmerBox(width: 300, height: 13),
              SizedBox(height: 6),
              ShimmerBox(width: 260, height: 13),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingLg,
          ),
          child: Row(
            children: const [
              ShimmerBox(width: 56, height: 16),
              SizedBox(width: AppConstants.spacingLg),
              ShimmerBox(width: 76, height: 16),
              SizedBox(width: AppConstants.spacingLg),
              ShimmerBox(width: 96, height: 16),
            ],
          ),
        ),
        const SizedBox(height: AppConstants.spacingMd),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingLg,
              0,
              AppConstants.spacingLg,
              AppConstants.spacingXl,
            ),
            children: const [
              ShimmerBox(height: 84),
              SizedBox(height: AppConstants.spacingSm),
              ShimmerBox(height: 84),
              SizedBox(height: AppConstants.spacingSm),
              ShimmerBox(height: 84),
            ],
          ),
        ),
      ],
    );
  }
}
