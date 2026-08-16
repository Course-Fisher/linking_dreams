import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// Read-only view of one payment/order — where every payment notification lands
/// (`transaction_initiated`, `transaction_completed`, `refund_approved`,
/// `refund_rejected`).
///
/// Opened one of two ways: by order id (`/transactions/:id`), or by course
/// (`/transactions/course/:courseId`) when the notification named the course
/// instead of the order. Passing both makes [courseId] a cross-check on a
/// candidate id — see [TransactionDetailCubit.load].
///
/// Deliberately not a checkout surface: retrying a failed payment goes through
/// the course's own enroll flow (`POST /enrollments/intent` 409-recovery), so
/// the only action offered here is jumping to the course when the order names
/// one.
class TransactionDetailScreen extends StatelessWidget {
  const TransactionDetailScreen({super.key, this.transactionId, this.courseId})
    : assert(
        transactionId != null || courseId != null,
        'the screen needs an order id, a course id, or both',
      );

  /// The order to open. May be a candidate when [courseId] is also given.
  final int? transactionId;

  /// The course whose payment this is, when known.
  final int? courseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TransactionDetailCubit>(
      create: (_) =>
          locator<TransactionDetailCubit>()
            ..load(transactionId: transactionId, courseId: courseId),
      child: const _TransactionDetailView(),
    );
  }
}

class _TransactionDetailView extends StatelessWidget {
  const _TransactionDetailView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TransactionDetailCubit>();
    return BaseScaffoldWrapper(
      onPullToRefresh: cubit.refresh,
      appBar: AppBar(title: const Text('Payment')),
      body: BlocBuilder<TransactionDetailCubit, TransactionDetailState>(
        builder: (context, state) {
          switch (state.status) {
            case TransactionDetailStatus.initial:
            case TransactionDetailStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case TransactionDetailStatus.failure:
              return _TransactionFailure(
                failure: state.failure ?? const Failure.unknown(),
                courseId: state.courseId,
                onRetry: cubit.refresh,
              );
            case TransactionDetailStatus.success:
              final transaction = state.transaction;
              if (transaction == null) return const SizedBox.shrink();
              return _TransactionBody(transaction: transaction);
          }
        },
      ),
    );
  }
}

/// The error state, plus the one thing still worth doing when the order itself
/// can't be shown: opening the course the notification was about. Without it a
/// payment notification that outlives its order dead-ends on a retry button
/// that will keep failing.
class _TransactionFailure extends StatelessWidget {
  const _TransactionFailure({
    required this.failure,
    required this.onRetry,
    this.courseId,
  });

  final Failure failure;
  final VoidCallback onRetry;
  final int? courseId;

  @override
  Widget build(BuildContext context) {
    if (courseId == null) {
      return AppErrorView(failure: failure, onRetry: onRetry);
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(
          child: AppErrorView(failure: failure, onRetry: onRetry),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spacingLg,
            0,
            AppConstants.spacingLg,
            AppConstants.spacingLg,
          ),
          child: CustomButton.outlined(
            text: 'View course',
            icon: const Icon(Icons.school_rounded, size: 18),
            isFullWidth: true,
            onPressed: () => context.pushReplacementNamed(
              AppRoutes.courseDetail,
              pathParameters: {'id': '$courseId'},
            ),
          ),
        ),
      ],
    );
  }
}

class _TransactionBody extends StatelessWidget {
  const _TransactionBody({required this.transaction});

  final PaymentTransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final hasCourseTitle = transaction.courseTitle?.trim().isNotEmpty ?? false;
    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingMd,
      ),
      children: [
        _StatusHeader(transaction: transaction),
        const SizedBox(height: AppConstants.spacingLg),
        if (hasCourseTitle) ...[
          _CourseCard(transaction: transaction),
          const SizedBox(height: AppConstants.spacingMd),
        ],
        CustomCard(
          child: Padding(
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            child: Column(
              children: [
                _DetailRow(label: 'Order', value: '#${transaction.id}'),
                if (transaction.createdAt != null)
                  _DetailRow(
                    label: 'Placed',
                    value: transaction.createdAt!.toLocal().mmmddyyyyhhmma,
                  ),
                if (transaction.reviewedAt != null)
                  _DetailRow(
                    label: 'Reviewed',
                    value: transaction.reviewedAt!.toLocal().mmmddyyyyhhmma,
                  ),
                if (transaction.originalAmount != null)
                  _DetailRow(
                    label: 'Price',
                    value: _rs(transaction.originalAmount),
                  ),
                if (_hasDiscount)
                  _DetailRow(
                    label: 'Discount',
                    value: '- ${_rs(transaction.discountAmount)}',
                  ),
                if (transaction.amount != null)
                  _DetailRow(
                    label: 'Paid amount',
                    value: _rs(transaction.amount),
                    emphasized: true,
                  ),
              ],
            ),
          ),
        ),
        // Manual (QR) checkout only — the student's uploaded proof and, once
        // staff attach one, the official invoice. Both are signed,
        // time-limited image URLs, previewable and downloadable in place.
        if (_hasProof || _hasInvoice) ...[
          const SizedBox(height: AppConstants.spacingMd),
          CustomCard(
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_hasProof) ...[
                    _AttachmentLabel('Your Payment Bill / Proof'),
                    const SizedBox(height: AppConstants.spacingSm),
                    BillImagePreview(
                      title: 'Payment Proof',
                      url:
                          transaction.paymentProofUrl ?? transaction.billImage!,
                    ),
                  ],
                  if (_hasProof && _hasInvoice)
                    const SizedBox(height: AppConstants.spacingMd),
                  if (_hasInvoice) ...[
                    _AttachmentLabel('Official Invoice'),
                    const SizedBox(height: AppConstants.spacingSm),
                    BillImagePreview(
                      title: 'Invoice',
                      url: transaction.invoiceImage!,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        // `remarks` (a general note) and `adminRemarks` (specifically why a
        // manual payment was rejected) are separate API fields — each gets its
        // own labeled block so neither reads as the other's explanation.
        if (_hasRemarks) ...[
          const SizedBox(height: AppConstants.spacingMd),
          CustomCard(
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (transaction.remarks?.isNotEmpty ?? false)
                    _RemarkBlock(label: 'Remarks', text: transaction.remarks!),
                  if ((transaction.remarks?.isNotEmpty ?? false) &&
                      (transaction.adminRemarks?.isNotEmpty ?? false))
                    const SizedBox(height: AppConstants.spacingMd),
                  if (transaction.adminRemarks?.isNotEmpty ?? false)
                    _RemarkBlock(
                      label: 'Admin remarks',
                      text: transaction.adminRemarks!,
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  bool get _hasDiscount {
    final discount = double.tryParse(transaction.discountAmount ?? '');
    return discount != null && discount > 0;
  }

  bool get _hasProof =>
      transaction.paymentProofUrl != null || transaction.billImage != null;

  bool get _hasInvoice => transaction.invoiceImage != null;

  bool get _hasRemarks =>
      (transaction.remarks?.isNotEmpty ?? false) ||
      (transaction.adminRemarks?.isNotEmpty ?? false);

  /// Amounts arrive as decimal strings (`"1125.00"`); render whole rupees the
  /// way the rest of the app does, or "Free" for a zero-amount order.
  static String _rs(String? amount) {
    final value = double.tryParse(amount ?? '');
    if (value == null) return 'Rs. ${amount ?? '—'}';
    if (value == 0) return 'Free';
    return 'Rs. ${value.toStringAsFixed(0)}';
  }
}

/// The course this order is for, named straight from the order row
/// (`course.title`) — tappable through to the course page when its id is also
/// known.
class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.transaction});

  final PaymentTransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final courseId = transaction.courseId;
    return CustomCard(
      onTap: courseId == null
          ? null
          : () => context.pushNamed(
              AppRoutes.courseDetail,
              pathParameters: {'id': '$courseId'},
            ),
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppConstants.radius),
              ),
              child: Icon(
                Icons.menu_book_rounded,
                color: colors.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Text(
                transaction.courseTitle!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (courseId != null) ...[
              const SizedBox(width: AppConstants.spacingSm),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }
}

class _AttachmentLabel extends StatelessWidget {
  const _AttachmentLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: context.textTheme.labelMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _RemarkBlock extends StatelessWidget {
  const _RemarkBlock({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.textTheme.labelLarge?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppConstants.spacingXs),
        Text(text, style: context.textTheme.bodyMedium),
      ],
    );
  }
}

/// Status medallion + label, colored the way the notification list colors the
/// matching types: green for money that went through, red for failed/rejected,
/// amber for still-pending.
class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.transaction});

  final PaymentTransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (icon, tint, label) = transaction.isCompleted
        ? (
            Icons.price_check_rounded,
            AppColors.successColor(context),
            'Completed',
          )
        : transaction.isFailed
        ? (Icons.money_off_rounded, colors.error, 'Failed')
        : transaction.isAwaitingReview
        ? (Icons.hourglass_top_rounded, AppColors.ratingText, 'Awaiting review')
        : transaction.isPending
        ? (Icons.hourglass_top_rounded, AppColors.ratingText, 'Pending')
        // A status this build doesn't know (e.g. a future `refunded`) still
        // renders — shown verbatim rather than mapped to a guess.
        : (
            Icons.receipt_long_rounded,
            colors.onSurfaceVariant,
            transaction.status,
          );

    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 34, color: tint),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          label,
          style: context.textTheme.titleLarge?.copyWith(
            color: tint,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingXs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: context.textTheme.bodyMedium?.copyWith(
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
