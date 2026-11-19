import 'package:flutter/material.dart';
import 'package:course_fisher/feature/course/index.dart';
import 'package:course_fisher/feature/home/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

/// A rich course row for the My Learning list: thumbnail, title, teacher, a
/// completion progress bar and a percentage / "Completed" badge.
class EnrollmentCard extends StatelessWidget {
  const EnrollmentCard({
    super.key,
    required this.enrollment,
    this.onTap,
    this.onReviewChanged,
  });

  final EnrollmentModel enrollment;
  final VoidCallback? onTap;

  /// Run after the student rates the course from this card, so the list can
  /// refresh. Without it the Rate affordance still works, it just doesn't
  /// trigger a reload.
  final Future<void> Function()? onReviewChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final course = enrollment.course;
    final progress = enrollment.progressFraction;
    final percent = (progress * 100).round();
    // Present even when the embedded course summary isn't.
    final courseId = enrollment.courseId ?? course?.id;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppConstants.radius + 4),
      child: Container(
        padding: const EdgeInsets.all(AppConstants.spacingSm),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.6),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 96,
              height: 96,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppConstants.radius),
                child: CourseThumbnail(url: course?.thumbnail),
              ),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    course?.title ?? 'Course',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (course != null) ...[
                    const SizedBox(height: 2),
                    CourseByline(course: course),
                  ],
                  if (course?.classTimeLabel != null) ...[
                    const SizedBox(height: 5),
                    CourseClassTime(course: course!),
                  ],
                  const SizedBox(height: AppConstants.spacingSm),
                  Row(
                    children: [
                      Expanded(child: GradientProgressBar(value: progress)),
                      const SizedBox(width: AppConstants.spacingSm),
                      if (enrollment.isCompleted)
                        Icon(
                          Icons.verified_rounded,
                          size: 18,
                          color: AppColors.successColor(context),
                        )
                      else
                        Text(
                          '$percent%',
                          style: context.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppConstants.spacingXs),
                  _AccessBadge(accessType: enrollment.accessType),
                  // Finishing a course is when people actually rate it, so the
                  // prompt lives here rather than on every row. It gets its own
                  // line: sharing the badge's row leaves 11px too little for
                  // the widest label ("Full access"), which then ellipsises.
                  if (enrollment.isCompleted && courseId != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: RateCourseButton(
                        dense: true,
                        courseId: courseId,
                        courseTitle: course?.title,
                        onChanged: onReviewChanged,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccessBadge extends StatelessWidget {
  const _AccessBadge({required this.accessType});

  final AccessType accessType;

  @override
  Widget build(BuildContext context) {
    final (label, IconData icon) = switch (accessType) {
      AccessType.full => ('Full access', Icons.lock_open_rounded),
      AccessType.partial => ('Partial', Icons.pie_chart_outline_rounded),
      AccessType.free => ('Free tier', Icons.card_giftcard_rounded),
      AccessType.unknown => ('Enrolled', Icons.check_circle_outline_rounded),
    };
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: colors.onSurfaceVariant),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
