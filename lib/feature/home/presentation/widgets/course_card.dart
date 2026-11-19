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
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 172,
        child: Column(
          // States the card's own sizing rather than inheriting it. A rail
          // gives its cards unbounded height, under which `max` already
          // collapses to this — but a card that is put anywhere bounded
          // (a grid cell, a SizedBox) should still be its content's height
          // and not stretch to fill.
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 3),
            CourseByline(course: course),
            if (course.classTimeLabel != null) ...[
              const SizedBox(height: 5),
              CourseClassTime(course: course),
            ],
            const SizedBox(height: 5),
            CourseRatingChip(avgRating: course.avgRating),
            const SizedBox(height: 4),
            CoursePriceTag(course: course),
            // One pill, the strongest the admin set — the card's height is
            // the rail's height (CLAUDE.md §3b), so a wrapping row of badges
            // would push the price out of every rail on Home.
            if (course.primaryLabel case final label?) ...[
              const SizedBox(height: 6),
              CourseLabelBadge(label: label),
            ],
          ],
        ),
      ),
    );
  }
}
