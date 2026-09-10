import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import 'refund_request_sheet.dart';

/// The refund block on the payment screen — one card that is either an offer
/// or a status, never both.
///
/// * No request filed and the order qualifies → the rules, plus the button
///   that opens [RefundRequestSheet].
/// * No request and the order doesn't qualify → the same rules and the one
///   sentence saying which of them it missed. Shown rather than hidden: "why
///   can't I ask for my money back" is a support ticket if it goes unanswered.
/// * A request already filed → where it stands, what was written, and the
///   reviewer's note once there is one.
///
/// Hidden entirely for an order that was never paid — there's no refund
/// conversation to have about money that never moved.
class RefundSection extends StatelessWidget {
  const RefundSection({super.key, required this.transaction, this.refund});

  final PaymentTransactionModel transaction;

  /// The request filed against this order, when there is one.
  final RefundModel? refund;

  @override
  Widget build(BuildContext context) {
    final filed = refund;
    if (filed == null && !transaction.isCompleted) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppConstants.spacingLg),
        const _SectionLabel('Refund'),
        const SizedBox(height: AppConstants.spacingSm),
        if (filed != null)
          _RefundStatusCard(refund: filed)
        else
          _RefundRequestCard(transaction: transaction),
      ],
    );
  }
}

/// The offer: what the rules are, whether this order meets them, and the way
/// in when it does.
class _RefundRequestCard extends StatelessWidget {
  const _RefundRequestCard({required this.transaction});

  final PaymentTransactionModel transaction;

  Future<void> _open(BuildContext context) async {
    final cubit = context.read<TransactionDetailCubit>();
    final filed = await RefundRequestSheet.show(
      context,
      transaction: transaction,
    );
    if (filed == null) return;
    // Fold the request straight into the screen — this card becomes the status
    // card without a round trip.
    cubit.applyRefund(filed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final eligibility = RefundPolicy.evaluate(transaction: transaction);
    final eligible = eligibility.isEligible;

    return CustomCard(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              eligible
                  ? 'Changed your mind about this course?'
                  : 'Refunds for this order',
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              RefundPolicy.reviewNote,
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            RefundCriteriaList(met: eligible),
            if (!eligible) ...[
              const SizedBox(height: AppConstants.spacingXs),
              _Notice(
                icon: Icons.lock_clock_rounded,
                tint: colors.onSurfaceVariant,
                text: eligibility.message!,
              ),
            ] else ...[
              if (eligibility.isClosingSoon) ...[
                const SizedBox(height: AppConstants.spacingXs),
                _Notice(
                  icon: Icons.schedule_rounded,
                  tint: AppColors.ratingText,
                  text: eligibility.daysLeft == 0
                      ? 'Today is the last day to request a refund on this '
                            'payment.'
                      : 'Only 1 day left to request a refund on this payment.',
                ),
              ],
              const SizedBox(height: AppConstants.spacingMd),
              CustomButton.outlined(
                text: 'Request a refund',
                icon: const Icon(Icons.assignment_return_rounded, size: 18),
                onPressed: () => _open(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The status: filed, and then whatever the reviewers decided.
class _RefundStatusCard extends StatelessWidget {
  const _RefundStatusCard({required this.refund});

  final RefundModel refund;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Same colour language as the payment hero and the notification list:
    // green for money coming back, red for a refusal, amber for a wait.
    final (icon, tint, blurb) = switch (refund.status) {
      RefundStatus.approved => (
        Icons.price_check_rounded,
        AppColors.successColor(context),
        'Your refund was approved. Our team will contact you and return the '
            'amount to the account you paid from.',
      ),
      RefundStatus.rejected => (
        Icons.money_off_rounded,
        colors.error,
        'This request wasn\'t approved. Contact support if you\'d like it '
            'looked at again.',
      ),
      _ => (
        Icons.hourglass_top_rounded,
        AppColors.ratingText,
        'Your request is with our team. They\'ll review it and contact you on '
            'your registered phone or email.',
      ),
    };

    return CustomCard(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 18, color: tint),
                ),
                const SizedBox(width: AppConstants.spacingSm + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        refund.status.label,
                        style: context.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: tint,
                        ),
                      ),
                      if (refund.createdAt != null)
                        Text(
                          'Requested ${refund.createdAt!.toLocal().mmmddyyyy}',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppConstants.spacingSm + 2),
            Text(
              blurb,
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            if (refund.reason?.trim().isNotEmpty ?? false) ...[
              const SizedBox(height: AppConstants.spacingMd),
              _LabelledText(label: 'Your reason', text: refund.reason!.trim()),
            ],
            // Only ever written by staff — the student's own words are above.
            if (refund.adminRemarks?.trim().isNotEmpty ?? false) ...[
              const SizedBox(height: AppConstants.spacingMd),
              _LabelledText(
                label: 'Response from our team',
                text: refund.adminRemarks!.trim(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LabelledText extends StatelessWidget {
  const _LabelledText({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.textTheme.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppConstants.spacingXs),
        Text(text, style: context.textTheme.bodyMedium),
      ],
    );
  }
}

/// A one-line aside under the rules — why the request can't be made, or that
/// the window is about to close.
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.tint, required this.text});

  final IconData icon;
  final Color tint;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: tint),
        const SizedBox(width: AppConstants.spacingSm),
        Expanded(
          child: Text(
            text,
            style: context.textTheme.bodySmall?.copyWith(
              color: tint,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Matches the heading style the rest of the payment screen uses over each
/// group of rows.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppConstants.spacingXs),
      child: Text(
        label,
        style: context.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
