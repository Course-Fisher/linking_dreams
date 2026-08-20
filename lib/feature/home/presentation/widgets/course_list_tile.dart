import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'course_meta.dart';

/// Horizontal row layout used for the vertical "Popular courses" list —
/// thumbnail on the left, title/teacher/rating/price stacked on the right,
/// mirroring Udemy's course list rows.
class CourseListTile extends StatelessWidget {
  const CourseListTile({
    super.key,
    required this.course,
    this.onTap,
    this.trailing,
  });

  final CourseModel course;
  final VoidCallback? onTap;

  /// Optional widget shown at the trailing edge (e.g. a wishlist heart).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppConstants.radius),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              height: 76,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      AppConstants.radiusImage,
                    ),
                    child: CourseThumbnail(url: course.thumbnail),
                  ),
                  Positioned(
                    left: 4,
                    top: 4,
                    child: CourseLevelBadge(level: course.level),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    course.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  if (course.teacher != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      course.teacher!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (course.classTimeLabel != null) ...[
                    const SizedBox(height: 5),
                    CourseClassTime(course: course),
                  ],
                  const SizedBox(height: 4),
                  CourseRatingChip(avgRating: course.avgRating),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      // Flexible so the price scales down (it's a scale-down
                      // FittedBox) instead of overflowing next to the badge.
                      Flexible(child: CoursePriceTag(course: course)),
                      if (course.isFeatured) ...[
                        const SizedBox(width: AppConstants.spacingSm),
                        const CourseBestsellerBadge(),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppConstants.spacingXs),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
