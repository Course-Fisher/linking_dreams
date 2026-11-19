import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// Skeleton for the notifications list — shimmering rows shaped like
/// [NotificationTile] (circular medallion, wrapped message, meta line) with the
/// same edge-to-edge padding and dividers, so nothing shifts when the real data
/// lands.
class NotificationListSkeleton extends StatelessWidget {
  const NotificationListSkeleton({super.key, this.rows = 8});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: EdgeInsets.only(
        bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
      ),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: rows,
      separatorBuilder: (context, _) => Divider(
        height: 1,
        indent: AppConstants.spacingMd + 44 + AppConstants.spacingMd - 4,
        color: context.colors.outlineVariant.withValues(alpha: 0.6),
      ),
      itemBuilder: (_, index) => _SkeletonRow(
        // Vary the last line so the block reads as text, not as a grid.
        tailWidthFactor: index.isEven ? 0.78 : 0.52,
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.tailWidthFactor});

  final double tailWidthFactor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingMd - 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ShimmerBox(
            width: 44,
            height: 44,
            borderRadius: BorderRadius.all(Radius.circular(22)),
          ),
          const SizedBox(width: AppConstants.spacingMd - 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ShimmerBox(height: 12),
                const SizedBox(height: AppConstants.spacingSm),
                FractionallySizedBox(
                  widthFactor: tailWidthFactor,
                  child: const ShimmerBox(height: 12),
                ),
                const SizedBox(height: AppConstants.spacingSm + 2),
                const SizedBox(width: 110, child: ShimmerBox(height: 9)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
