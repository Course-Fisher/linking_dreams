import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'course_meta.dart';

/// A large-photo course card for the "Featured courses" rail — a wider, more
/// prominent variant of [CourseCard] used to spotlight `isFeatured` courses.
class FeaturedCourseCard extends StatelessWidget {
  const FeaturedCourseCard({
    super.key,
    required this.course,
    this.onTap,
    this.overlay,
  });

  final CourseModel course;
  final VoidCallback? onTap;

  /// Optional widget pinned to the top-right of the thumbnail (e.g. a wishlist
  /// heart).
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppConstants.radius),
      child: SizedBox(
        width: 300,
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
                    left: 8,
                    top: 8,
                    child: CourseLevelBadge(level: course.level),
                  ),
                  if (overlay != null)
                    Positioned(right: 8, top: 8, child: overlay!),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              course.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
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
              const SizedBox(height: 6),
              CourseClassTime(course: course),
            ],
            const SizedBox(height: 4),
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
