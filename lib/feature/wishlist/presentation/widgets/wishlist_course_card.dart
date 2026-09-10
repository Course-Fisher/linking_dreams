import 'package:flutter/material.dart';
import 'package:course_fisher/feature/home/index.dart';

import '../../../../core/index.dart';
import 'wishlist_heart_button.dart';

/// A grid tile for the Wishlist screen: thumbnail with an overlaid remove
/// heart, level badge, title, rating and price.
class WishlistCourseCard extends StatelessWidget {
  const WishlistCourseCard({super.key, required this.course, this.onTap});

  final CourseModel course;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppConstants.radius + 4),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.6),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.05),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CourseThumbnail(url: course.thumbnail),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: CourseLevelBadge(level: course.level),
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: WishlistHeartButton(course: course, size: 18),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppConstants.spacingSm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    course.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  CourseByline(course: course),
                  if (course.classTimeLabel != null) ...[
                    const SizedBox(height: 5),
                    CourseClassTime(course: course),
                  ],
                  const SizedBox(height: 4),
                  CourseRatingChip(avgRating: course.avgRating),
                  const SizedBox(height: 4),
                  CoursePriceTag(course: course),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
