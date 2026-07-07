import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

/// Course thumbnail with a network image, a loading spinner, and a graceful
/// fallback icon when there's no image or it fails to load. Shared by
/// [CourseCard] and [CourseListTile] so both layouts look consistent.
class CourseThumbnail extends StatelessWidget {
  const CourseThumbnail({super.key, this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) return _placeholder(context);
    return Image.network(
      url!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _placeholder(context),
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _placeholder(context, loading: true),
    );
  }

  Widget _placeholder(BuildContext context, {bool loading = false}) {
    return ColoredBox(
      color: context.colors.surfaceContainerHigh,
      child: Center(
        child: loading
            ? const CircularProgressIndicator(strokeWidth: 2)
            : Icon(
                Icons.play_circle_outline,
                color: context.colors.onSurfaceVariant,
              ),
      ),
    );
  }
}

/// Rounded label for [CourseModel.level] (e.g. "Beginner"), meant to sit as an
/// overlay on top of a [CourseThumbnail].
class CourseLevelBadge extends StatelessWidget {
  const CourseLevelBadge({super.key, required this.level});

  final CourseLevel level;

  @override
  Widget build(BuildContext context) {
    if (level == CourseLevel.unknown) return const SizedBox.shrink();
    final colors = context.colors;
    final label = level.name[0].toUpperCase() + level.name.substring(1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: colors.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Star + [avgRating] to one decimal place. Renders nothing when the course
/// has no ratings yet.
class CourseRatingChip extends StatelessWidget {
  const CourseRatingChip({super.key, required this.avgRating});

  final double? avgRating;

  @override
  Widget build(BuildContext context) {
    if (avgRating == null) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 14, color: Colors.amber.shade700),
        const SizedBox(width: 2),
        Text(
          avgRating!.toStringAsFixed(1),
          style: context.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// Price display: a "Free" label for free courses, otherwise the (possibly
/// discounted) price with the original struck through.
class CoursePriceTag extends StatelessWidget {
  const CoursePriceTag({super.key, required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (course.isFree) {
      return Text(
        'Free',
        style: context.textTheme.labelLarge?.copyWith(
          color: AppColors.successColor(context),
          fontWeight: FontWeight.w700,
        ),
      );
    }

    final display = course.displayPrice;
    if (display == null) return const SizedBox.shrink();

    // Scale-down guards against overflow on narrow cards (e.g. the 2-up
    // wishlist grid) when both the discounted and struck-through prices show.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Rs. ${display.toStringAsFixed(0)}',
            style: context.textTheme.labelLarge?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (course.hasDiscount && course.originalPrice != null) ...[
            const SizedBox(width: AppConstants.spacingXs),
            Text(
              'Rs. ${course.originalPrice!.toStringAsFixed(0)}',
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                decoration: TextDecoration.lineThrough,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
