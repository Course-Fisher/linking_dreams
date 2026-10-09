import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

/// Course thumbnail with a network image, a loading spinner, and a graceful
/// fallback icon when there's no image or it fails to load. Shared by
/// [CourseCard] and [CourseListTile] so both layouts look consistent.
class CourseThumbnail extends StatelessWidget {
  const CourseThumbnail({super.key, this.url, this.soldOut = false});

  final String? url;

  /// Draws a "Sold out" scrim over the artwork.
  ///
  /// Over the image rather than under the title on purpose: the cards that
  /// need this sit in fixed-height rails and grid cells (CLAUDE.md §3b), where
  /// one more line of content pushes the price out of the tile. The overlay
  /// costs no vertical space at all.
  ///
  /// Only the wishlist passes it — every discovery surface filters a sold-out
  /// course out instead of drawing one.
  final bool soldOut;

  @override
  Widget build(BuildContext context) {
    final image = AdaptiveImage(
      imageUrl: url,
      placeholderBuilder: (context) => _placeholder(context),
      loadingBuilder: (context) => _placeholder(context, loading: true),
      errorBuilder: (context, _) => _placeholder(context),
    );
    if (!soldOut) return image;
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        ColoredBox(
          color: context.colors.scrim.withValues(alpha: 0.55),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(AppConstants.radius),
              ),
              child: Text(
                'Sold out',
                style: context.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: context.colors.onSurface,
                ),
              ),
            ),
          ),
        ),
      ],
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

/// Rounded label for [CourseModel.level] (e.g. "Beginner").
///
/// Drawn as a tinted chip in the card body by default — it used to overlay
/// the thumbnail, where it covered the artwork's own text. [onImage] keeps
/// the dark glass variant for the few places that still want it over a photo.
class CourseLevelBadge extends StatelessWidget {
  const CourseLevelBadge({
    super.key,
    required this.level,
    this.onImage = false,
  });

  final CourseLevel level;
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    if (level == CourseLevel.unknown) return const SizedBox.shrink();
    final label = level.name[0].toUpperCase() + level.name.substring(1);
    if (!onImage) {
      final colors = context.colors;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppConstants.radius + 2),
        ),
        child: Text(
          label,
          style: context.textTheme.labelSmall?.copyWith(
            color: colors.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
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

/// How long the course runs end to end — "2 weeks", "10 days" — as quiet grey
/// meta text rather than a badge: it's a useful fact, not a headline, and the
/// cards already carry a level badge, a class-time pill and a price.
///
/// Renders nothing when the length is unknown.
class CourseDurationText extends StatelessWidget {
  const CourseDurationText({super.key, required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final label = course.durationLabel;
    if (label == null) return const SizedBox.shrink();

    final color = context.colors.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.event_rounded, size: 12, color: color),
        const SizedBox(width: 3),
        Text(
          label,
          maxLines: 1,
          style: context.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// The line under a card's title: who teaches it on the left, how long it runs
/// on the right. Both halves are optional — with neither, the row disappears
/// and the card closes up around it.
///
/// Sharing one row is what keeps the length free: every card here sits in a
/// fixed-height rail or grid cell, so an extra line of its own would push the
/// price out the bottom.
class CourseByline extends StatelessWidget {
  const CourseByline({super.key, required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final teacher = course.teacher?.name;
    if (teacher == null && course.durationLabel == null) {
      return const SizedBox.shrink();
    }

    return Row(
      children: [
        if (teacher != null)
          Expanded(
            child: Text(
              teacher,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          )
        else
          const Spacer(),
        if (course.durationLabel != null) ...[
          const SizedBox(width: AppConstants.spacingSm),
          CourseDurationText(course: course),
        ],
      ],
    );
  }
}

/// One of the admin's marketing pills — "Bestseller", "Hot & New" or
/// "Value for money" — in the colour family that label owns.
///
/// Which label a course wears is the backend's call (`labels[]` /
/// `labelOverride`); this widget only draws it. It used to be a hardcoded
/// "Bestseller" gated on [CourseModel.isFeatured], which printed the wrong
/// word on a course the admin had labelled "Value for money" and no word at
/// all on the courses that really were bestsellers.
class CourseLabelBadge extends StatelessWidget {
  const CourseLabelBadge({super.key, required this.label});

  final CourseLabel label;

  (Color, Color) get _colours => switch (label) {
    CourseLabel.bestSeller => (
      AppColors.bestsellerBackground,
      AppColors.bestsellerText,
    ),
    CourseLabel.hotNew => (AppColors.hotNewBackground, AppColors.hotNewText),
    CourseLabel.valueForMoney => (
      AppColors.valueForMoneyBackground,
      AppColors.valueForMoneyText,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = _colours;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        label.display,
        style: context.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Every badge the course carries, wrapping onto a second line if it has to.
/// For the course-detail page only — cards show [CourseModel.primaryLabel]
/// alone, because they sit in fixed-height rails that a second row of pills
/// would overflow.
///
/// Renders nothing when the course is unlabelled, so the caller can place it
/// unconditionally.
class CourseLabelBadges extends StatelessWidget {
  const CourseLabelBadges({super.key, required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final labels = course.displayLabels;
    if (labels.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AppConstants.spacingSm,
      runSpacing: AppConstants.spacingSm,
      children: [for (final label in labels) CourseLabelBadge(label: label)],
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

/// The cohort's daily class window ("6:00 AM - 8:00 AM") — shown on every
/// course card so a student can tell whether the timetable fits before they
/// open the course. Pairs with [CourseDurationBadge] on the thumbnail: this
/// answers "what time each day?", that one "for how long?".
///
/// Renders nothing when the course carries no schedule, so callers can drop it
/// into a card unconditionally; the surrounding `if` is only there to keep the
/// spacing above it from collapsing into a gap.
class CourseClassTime extends StatelessWidget {
  const CourseClassTime({super.key, required this.course, this.onDark = false});

  final CourseModel course;

  /// Set on cards that sit over a photo or dark gradient — the pill switches
  /// to a white wash so it stays readable instead of sinking into the image.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final label = course.classTimeLabel;
    if (label == null) return const SizedBox.shrink();

    final tint = onDark ? Colors.white : context.colors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: onDark ? 0.18 : 0.07),
        borderRadius: BorderRadius.circular(AppConstants.radius),
        border: Border.all(color: tint.withValues(alpha: onDark ? 0.35 : 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded, size: 12, color: tint),
          const SizedBox(width: 4),
          // Scale-down rather than ellipsize: a half-shown time is worse than
          // a slightly smaller one on the narrow rail cards.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: context.textTheme.labelSmall?.copyWith(
                  color: tint,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
