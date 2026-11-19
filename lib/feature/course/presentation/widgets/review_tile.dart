import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review});

  final ReviewModel review;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Row(
                children: List.generate(
                  5,
                  (index) => Icon(
                    index < review.rating
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 16,
                    color: AppColors.ratingStar,
                  ),
                ),
              ),
              if (review.studentName != null) ...[
                const SizedBox(width: AppConstants.spacingSm),
                Text(
                  review.studentName!,
                  style: context.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          if (review.comment != null) ...[
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              review.comment!,
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
