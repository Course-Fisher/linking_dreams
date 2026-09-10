import 'package:flutter/material.dart';
import 'package:course_fisher/feature/home/index.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// The hero "pick up where you left off" card at the top of My Learning — a
/// gradient panel over the course thumbnail with a resume CTA.
class ContinueLearningCard extends StatelessWidget {
  const ContinueLearningCard({super.key, required this.enrollment, this.onTap});

  final EnrollmentModel enrollment;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final course = enrollment.course;
    final progress = enrollment.progressFraction;
    final percent = (progress * 100).round();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppConstants.radius + 8),
      child: Container(
        // Fits the tallest content — two-line title plus the schedule pill —
        // with a little headroom for larger system text.
        height: 180,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppConstants.radius + 8),
          boxShadow: [
            BoxShadow(
              color: context.colors.primary.withValues(alpha: 0.25),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CourseThumbnail(url: course?.thumbnail),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.black.withValues(alpha: 0.82),
                    Colors.black.withValues(alpha: 0.35),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // The course's length rides alongside the banner chip
                  // rather than under the title: this card is a fixed height,
                  // and the top row has the room to spare.
                  Row(
                    children: [
                      _OverlayChip(
                        label: 'CONTINUE LEARNING',
                        letterSpacing: 0.8,
                      ),
                      if (course?.durationLabel != null) ...[
                        const SizedBox(width: AppConstants.spacingSm),
                        _OverlayChip(label: course!.durationLabel!),
                      ],
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course?.title ?? 'Course',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (course?.classTimeLabel != null) ...[
                        const SizedBox(height: 6),
                        CourseClassTime(course: course!, onDark: true),
                      ],
                      const SizedBox(height: AppConstants.spacingSm),
                      Row(
                        children: [
                          Expanded(
                            child: GradientProgressBar(
                              value: progress,
                              height: 7,
                            ),
                          ),
                          const SizedBox(width: AppConstants.spacingSm),
                          Text(
                            '$percent%',
                            style: context.textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: AppConstants.spacingSm),
                          const CircleAvatar(
                            radius: 16,
                            backgroundColor: Colors.white,
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
                    ],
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

/// A translucent white pill for the labels that sit on this card's photo.
class _OverlayChip extends StatelessWidget {
  const _OverlayChip({required this.label, this.letterSpacing});

  final String label;
  final double? letterSpacing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          letterSpacing: letterSpacing,
        ),
      ),
    );
  }
}
