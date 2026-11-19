import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';
import 'learn_file_row.dart';

/// An assignment card: brief + due/score, the student's submission status, and
/// a Submit/Resubmit action. Graded submissions show the score and feedback.
class ModuleAssignmentTile extends StatelessWidget {
  const ModuleAssignmentTile({
    super.key,
    required this.assignment,
    required this.submission,
    required this.onSubmit,
  });

  final ModuleAssignmentModel assignment;
  final AssignmentSubmissionModel? submission;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sub = submission;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  assignment.title,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              _StatusChip(assignment: assignment, submission: sub),
            ],
          ),
          const SizedBox(height: AppConstants.spacingXs),
          Wrap(
            spacing: AppConstants.spacingMd,
            runSpacing: 2,
            children: [
              if (assignment.dueAt != null)
                _meta(
                  context,
                  Icons.event_outlined,
                  'Due ${DateFormat.yMMMd().format(assignment.dueAt!.toLocal())}',
                ),
              if (assignment.maxScore != null)
                _meta(
                  context,
                  Icons.grade_outlined,
                  'Max ${assignment.maxScore}',
                ),
            ],
          ),
          if (assignment.description != null &&
              assignment.description!.trim().isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              stripHtml(assignment.description!),
              style: context.textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
          ],
          if (assignment.files.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingXs),
            for (final file in assignment.files) LearnFileRow(file: file),
          ],
          if (sub != null) ...[
            const SizedBox(height: AppConstants.spacingSm),
            _SubmittedNote(submission: sub),
          ],
          if (sub != null && sub.isGraded) ...[
            const SizedBox(height: AppConstants.spacingSm),
            _GradedNote(assignment: assignment, submission: sub),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          SizedBox(
            width: double.infinity,
            child: CustomButton(
              text: sub != null ? 'Resubmit' : 'Submit',
              variant: sub != null
                  ? CustomButtonVariant.outlined
                  : CustomButtonVariant.filled,
              onPressed: onSubmit,
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(BuildContext context, IconData icon, String label) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: colors.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          label,
          style: context.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.assignment, required this.submission});

  final ModuleAssignmentModel assignment;
  final AssignmentSubmissionModel? submission;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (String label, Color color) = switch (submission) {
      null => ('Not submitted', colors.onSurfaceVariant),
      final s when s.isGraded => (
        assignment.maxScore != null
            ? '${s.score ?? '—'}/${assignment.maxScore}'
            : 'Graded',
        AppColors.successColor(context),
      ),
      _ => ('Submitted', colors.primary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _GradedNote extends StatelessWidget {
  const _GradedNote({required this.assignment, required this.submission});

  final ModuleAssignmentModel assignment;
  final AssignmentSubmissionModel submission;

  @override
  Widget build(BuildContext context) {
    final success = AppColors.successColor(context);
    final score = assignment.maxScore != null
        ? '${submission.score ?? '—'} / ${assignment.maxScore}'
        : (submission.score ?? 'Graded');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingSm + 2),
      decoration: BoxDecoration(
        color: success.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppConstants.radius),
        border: Border.all(color: success.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_rounded, size: 16, color: success),
              const SizedBox(width: AppConstants.spacingXs),
              Text(
                'Score: $score',
                style: context.textTheme.labelLarge?.copyWith(
                  color: success,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (submission.feedback != null &&
              submission.feedback!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              submission.feedback!.trim(),
              style: context.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// What the student handed in — the note, the links and the files — so a
/// resubmit starts from something visible rather than a bare "Resubmit".
class _SubmittedNote extends StatelessWidget {
  const _SubmittedNote({required this.submission});

  final AssignmentSubmissionModel submission;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final notes = submission.notes?.trim();
    final hasNotes = notes != null && notes.isNotEmpty;
    if (!hasNotes && submission.links.isEmpty && submission.files.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingSm + 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your submission',
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (hasNotes) ...[
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              notes,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ],
          for (final link in submission.links)
            Padding(
              padding: const EdgeInsets.only(top: AppConstants.spacingXs),
              child: InkWell(
                onTap: () => openExternalUrl(link),
                child: Row(
                  children: [
                    Icon(Icons.link_rounded, size: 16, color: colors.primary),
                    const SizedBox(width: AppConstants.spacingXs),
                    Expanded(
                      child: Text(
                        link,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final file in submission.files) LearnFileRow(file: file),
        ],
      ),
    );
  }
}
