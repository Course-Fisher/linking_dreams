import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'course_meta.dart';

/// Vertical course card used in horizontal rails (e.g. "Recommended for you").
/// Mirrors Udemy's course card: near-square thumbnail, bold two-line title,
/// instructor, rating, price and an optional "Bestseller" badge.
class CourseCard extends StatelessWidget {
  const CourseCard({super.key, required this.course, this.onTap, this.overlay});

  final CourseModel course;
  final VoidCallback? onTap;

  /// Optional widget pinned to the top-right of the thumbnail (e.g. a wishlist
  /// heart). Kept generic so this widget stays decoupled from the wishlist
  /// feature.
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 172,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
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
                    left: 6,
                    top: 6,
                    child: CourseLevelBadge(level: course.level),
                  ),
                  if (overlay != null)
                    Positioned(right: 6, top: 6, child: overlay!),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              course.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.25,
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
            const SizedBox(height: 5),
            CourseRatingChip(avgRating: course.avgRating),
            const SizedBox(height: 4),
            CoursePriceTag(course: course),
            if (course.isFeatured) ...[
              const SizedBox(height: 6),
              const CourseBestsellerBadge(),
            ],
          ],
        ),
      ),
    );
  }
}
