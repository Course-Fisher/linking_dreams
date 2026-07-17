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
    return AdaptiveImage(
      imageUrl: url,
      placeholderBuilder: (context) => _placeholder(context),
      loadingBuilder: (context) => _placeholder(context, loading: true),
      errorBuilder: (context, _) => _placeholder(context),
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppConstants.radius + 2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.black.withValues(alpha: 0.55),
              Colors.black.withValues(alpha: 0.40),
            ],
          ),
          borderRadius: BorderRadius.circular(AppConstants.radius + 2),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: context.textTheme.labelSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}

/// The yellow "Bestseller" pill Udemy shows on standout courses. Driven by
/// [CourseModel.isFeatured].
class CourseBestsellerBadge extends StatelessWidget {
  const CourseBestsellerBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.bestsellerBackground,
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        'Bestseller',
        style: context.textTheme.labelSmall?.copyWith(
          color: AppColors.bestsellerText,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Udemy-style rating: a bold orange numeric average followed by a five-star
/// row (with a half-star for the fractional part). Renders nothing when the
/// course has no ratings yet.
class CourseRatingChip extends StatelessWidget {
  const CourseRatingChip({super.key, required this.avgRating});

  final double? avgRating;

  @override
  Widget build(BuildContext context) {
    final rating = avgRating;
    if (rating == null) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          rating.toStringAsFixed(1),
          style: context.textTheme.labelMedium?.copyWith(
            color: AppColors.ratingText,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 3),
        for (var i = 0; i < 5; i++)
          Icon(
            rating >= i + 1
                ? Icons.star_rounded
                : (rating >= i + 0.5
                      ? Icons.star_half_rounded
                      : Icons.star_border_rounded),
            size: 14,
            color: AppColors.ratingStar,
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
        style: context.textTheme.titleSmall?.copyWith(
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
            style: context.textTheme.titleSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (course.hasDiscount && course.originalPrice != null) ...[
            const SizedBox(width: AppConstants.spacingXs),
            Text(
              'Rs. ${course.originalPrice!.toStringAsFixed(0)}',
              style: context.textTheme.bodySmall?.copyWith(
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
