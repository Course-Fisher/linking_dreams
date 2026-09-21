import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import 'star_rating_input.dart';

/// What the student did in the sheet. `null` from [WriteReviewSheet.show]
/// means they dismissed it without changing anything.
enum ReviewSheetResult { saved, deleted }

/// The bottom sheet a student rates a course in: 1–5 stars plus an optional
/// comment, posting to `POST /courses/:courseId/reviews`.
///
/// It opens on both course detail and My Learning, so it's a sheet rather than
/// a route. On open it looks up whether the student already reviewed this
/// course and, if so, pre-fills the form and switches to edit/delete.
class WriteReviewSheet extends StatelessWidget {
  const WriteReviewSheet._({required this.courseId, this.courseTitle});

  final int courseId;
  final String? courseTitle;

  /// Opens the sheet and resolves once it closes. The caller is responsible
  /// for refreshing and for the confirmation snackbar — firing one from inside
  /// would race the pop and be swallowed.
  static Future<ReviewSheetResult?> show(
    BuildContext context, {
    required int courseId,
    String? courseTitle,
  }) {
    return CustomBottomSheet.show<ReviewSheetResult>(
      context: context,
      title: 'Rate this course',
      child: WriteReviewSheet._(courseId: courseId, courseTitle: courseTitle),
    );
  }

  /// Opens the sheet, confirms the outcome and runs [onChanged] when the
  /// review actually changed. Shared by every entry point so the wording and
  /// the refresh can't drift between them.
  static Future<void> open(
    BuildContext context, {
    required int courseId,
    String? courseTitle,
    Future<void> Function()? onChanged,
  }) async {
    final result = await show(
      context,
      courseId: courseId,
      courseTitle: courseTitle,
    );
    if (result == null) return;
    if (context.mounted) {
      context.showSnackBar(
        result == ReviewSheetResult.deleted
            ? 'Your review was deleted.'
            : 'Thanks for rating this course!',
      );
    }
    // The average, the histogram and the review list all move — refetch.
    await onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<WriteReviewCubit>(
      create: (_) => locator<WriteReviewCubit>()..load(courseId),
      child: _WriteReviewForm(courseTitle: courseTitle),
    );
  }
}

class _WriteReviewForm extends StatefulWidget {
  const _WriteReviewForm({this.courseTitle});

  final String? courseTitle;

  @override
  State<_WriteReviewForm> createState() => _WriteReviewFormState();
}

class _WriteReviewFormState extends State<_WriteReviewForm> {
  final _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WriteReviewCubit>();
    return BlocConsumer<WriteReviewCubit, WriteReviewState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.failure != current.failure,
      listener: (context, state) {
        // The lookup finished — seed the box with the existing comment. Done
        // here rather than in `build` so later keystrokes aren't overwritten.
        if (state.status == WriteReviewStatus.ready &&
            _commentController.text.isEmpty &&
            state.comment.isNotEmpty) {
          _commentController.text = state.comment;
        }
        if (state.isFinished) {
          Navigator.of(context).pop(
            state.status == WriteReviewStatus.deleted
                ? ReviewSheetResult.deleted
                : ReviewSheetResult.saved,
          );
        }
      },
      builder: (context, state) {
        if (state.status == WriteReviewStatus.loading) {
          return const SizedBox(
            height: 180,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final colors = context.colors;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.courseTitle != null) ...[
              Text(
                widget.courseTitle!,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppConstants.spacingMd),
            ],
            StarRatingInput(
              rating: state.rating,
              enabled: !state.isBusy,
              onChanged: cubit.setRating,
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              _ratingLabel(state.rating),
              textAlign: TextAlign.center,
              style: context.textTheme.titleSmall?.copyWith(
                color: state.rating == 0
                    ? colors.onSurfaceVariant
                    : AppColors.ratingText,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            CustomTextField(
              controller: _commentController,
              enabled: !state.isBusy,
              maxLines: 5,
              hintText:
                  'Tell other students what this course was like '
                  '(optional)',
              inputFormatters: [LengthLimitingTextInputFormatter(1000)],
              onChanged: cubit.setComment,
            ),
            if (state.failure != null) ...[
              const SizedBox(height: AppConstants.spacingSm),
              Text(
                state.failure!.displayMessage,
                style: context.textTheme.bodySmall?.copyWith(
                  color: colors.error,
                ),
              ),
            ],
            const SizedBox(height: AppConstants.spacingMd),
            CustomButton(
              text: state.isEditing ? 'Update review' : 'Submit review',
              isLoading: state.isBusy,
              onPressed: state.canSubmit ? cubit.submit : null,
            ),
            if (state.isEditing) ...[
              const SizedBox(height: AppConstants.spacingXs),
              TextButton(
                onPressed: state.isBusy
                    ? null
                    : () => _confirmDelete(context, cubit),
                style: TextButton.styleFrom(foregroundColor: colors.error),
                child: const Text('Delete review'),
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WriteReviewCubit cubit,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete review?'),
        content: const Text(
          'Your rating and comment will be removed from this course.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: dialogContext.colors.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await cubit.deleteReview();
  }
}

String _ratingLabel(int rating) => switch (rating) {
  1 => 'Awful — not what I expected',
  2 => 'Poor — needs work',
  3 => 'Average — could be better',
  4 => 'Good — worth taking',
  5 => 'Amazing — loved it',
  _ => 'Tap a star to rate',
};
