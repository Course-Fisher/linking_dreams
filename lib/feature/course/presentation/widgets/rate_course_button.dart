import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import 'write_review_sheet.dart';

/// "Rate this course" — opens [WriteReviewSheet].
///
/// Only show it to a student who's enrolled: the write endpoints answer `403`
/// to everyone else.
class RateCourseButton extends StatelessWidget {
  const RateCourseButton({
    super.key,
    required this.courseId,
    this.courseTitle,
    this.onChanged,
    this.dense = false,
    this.fullWidth = false,
  });

  final int courseId;
  final String? courseTitle;

  /// Run after the review changed, to refresh whatever shows it.
  final Future<void> Function()? onChanged;

  /// Compact text-button styling for tight rows (the My Learning card).
  final bool dense;

  /// Stretch to the available width. On course detail this is the section's
  /// primary action, so it takes the full column; ignored when [dense].
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    if (dense) {
      // Hand-rolled row rather than `TextButton.icon` so the icon/label gap is
      // ours: this sits beside the access badge in a column the thumbnail has
      // already narrowed, and the button's default 8px gap costs the badge
      // characters it can't spare.
      return TextButton(
        onPressed: () => _open(context),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingXs,
          ),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_border_rounded, size: 14),
            const SizedBox(width: 2),
            Text(
              'Rate',
              style: context.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }
    return CustomButton.outlined(
      text: 'Rate this course',
      isFullWidth: fullWidth,
      icon: const Icon(Icons.star_border_rounded, size: 20),
      onPressed: () => _open(context),
    );
  }

  void _open(BuildContext context) => WriteReviewSheet.open(
    context,
    courseId: courseId,
    courseTitle: courseTitle,
    onChanged: onChanged,
  );
}
