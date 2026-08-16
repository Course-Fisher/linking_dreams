import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// Read-only view of one payment/order — where a `transaction`-targeted
/// notification lands (`transaction_initiated`, `refund_approved`,
/// `refund_rejected`).
///
/// Deliberately not a checkout surface: retrying a failed payment goes through
/// the course's own enroll flow (`POST /enrollments/intent` 409-recovery), so
/// the only action offered here is jumping to the course when the order names
/// one.
class TransactionDetailScreen extends StatelessWidget {
  const TransactionDetailScreen({super.key, required this.transactionId});

  final int transactionId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TransactionDetailCubit>(
      create: (_) => locator<TransactionDetailCubit>()..load(transactionId),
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
              return AppErrorView(
                failure: state.failure ?? const Failure.unknown(),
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

class _TransactionBody extends StatelessWidget {
  const _TransactionBody({required this.transaction});

  final PaymentTransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
      children: [
        _StatusHeader(transaction: transaction),
        const SizedBox(height: AppConstants.spacingLg),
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
        // The admin's reason rides on rejected manual (QR) payments — it's the
        // one piece of text that explains a `failed` row, so give it a card.
        if (transaction.adminRemarks?.isNotEmpty ?? false) ...[
          const SizedBox(height: AppConstants.spacingMd),
          CustomCard(
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Remarks',
                    style: context.textTheme.labelLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingXs),
                  Text(
                    transaction.adminRemarks!,
                    style: context.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        ],
        if (transaction.courseId != null) ...[
          const SizedBox(height: AppConstants.spacingLg),
          FilledButton.icon(
            onPressed: () => context.pushNamed(
              AppRoutes.courseDetail,
              pathParameters: {'id': '${transaction.courseId}'},
            ),
            icon: const Icon(Icons.school_rounded),
            label: const Text('View course'),
          ),
        ],
      ],
    );
  }

  bool get _hasDiscount {
    final discount = double.tryParse(transaction.discountAmount ?? '');
    return discount != null && discount > 0;
  }

  /// Amounts arrive as decimal strings (`"1125.00"`); render whole rupees the
  /// way the rest of the app does.
  static String _rs(String? amount) {
    final value = double.tryParse(amount ?? '');
    return value == null
        ? 'Rs. ${amount ?? '—'}'
        : 'Rs. ${value.toStringAsFixed(0)}';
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
