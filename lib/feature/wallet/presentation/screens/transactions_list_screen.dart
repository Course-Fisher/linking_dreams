import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../auth/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// "My Transactions" — every order the student has placed (`GET
/// /transactions`), newest first. Tapping a row opens [TransactionDetailScreen]
/// by id, which hits `GET /transactions/:id` for the single, authoritative
/// copy of that order.
class TransactionsListScreen extends StatelessWidget {
  const TransactionsListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: locator<AuthCubit>(),
      builder: (context, auth) {
        if (!auth.isAuthenticated) {
          return BaseScaffoldWrapper(
            appBar: AppBar(title: const Text('My Transactions')),
            body: const LoginRequiredView(
              icon: Icons.receipt_long_outlined,
              title: 'Track your payments',
              message: 'Log in to see every order and its payment status.',
            ),
          );
        }
        return BlocProvider<TransactionsListCubit>(
          create: (_) => locator<TransactionsListCubit>()..load(),
          child: const _TransactionsListView(),
        );
      },
    );
  }
}

class _TransactionsListView extends StatelessWidget {
  const _TransactionsListView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TransactionsListCubit>();
    return BaseScaffoldWrapper(
      onPullToRefresh: cubit.refresh,
      hPadding: 0,
      appBar: AppBar(title: const Text('My Transactions')),
      body: BlocBuilder<TransactionsListCubit, TransactionsListState>(
        builder: (context, state) {
          return AnimatedContentSwitcher(
            expand: true,
            child: switch (state.status) {
              TransactionsListStatus.initial ||
              TransactionsListStatus.loading => const Center(
                key: ValueKey('loading'),
                child: CircularProgressIndicator(),
              ),
              TransactionsListStatus.failure => AppErrorView(
                key: const ValueKey('failure'),
                failure: state.failure!,
                onRetry: cubit.load,
              ),
              TransactionsListStatus.success when state.transactions.isEmpty =>
                const PremiumEmptyView(
                  key: ValueKey('empty'),
                  icon: Icons.receipt_long_outlined,
                  title: 'No transactions yet',
                  message:
                      "Orders you place will show up here, along with "
                      "their payment status.",
                ),
              TransactionsListStatus.success => _TransactionsList(
                key: const ValueKey('content'),
                transactions: state.transactions,
              ),
            },
          );
        },
      ),
    );
  }
}

class _TransactionsList extends StatelessWidget {
  const _TransactionsList({super.key, required this.transactions});

  final List<PaymentTransactionModel> transactions;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView.separated(
      padding: EdgeInsets.only(
        bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: transactions.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: AppConstants.spacingMd,
        endIndent: AppConstants.spacingMd,
        color: colors.outlineVariant.withValues(alpha: 0.6),
      ),
      itemBuilder: (context, index) =>
          _TransactionTile(transaction: transactions[index]),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.transaction});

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
        : transaction.isRejected
        ? (Icons.money_off_rounded, colors.error, 'Rejected')
        : transaction.isFailed
        ? (Icons.money_off_rounded, colors.error, 'Failed')
        : transaction.isAwaitingReview
        ? (Icons.hourglass_top_rounded, AppColors.ratingText, 'In review')
        : transaction.isAwaitingProof
        ? (Icons.upload_file_rounded, AppColors.ratingText, 'Awaiting proof')
        : transaction.isRefunded
        ? (
            Icons.assignment_return_rounded,
            AppColors.successColor(context),
            'Refunded',
          )
        : (Icons.hourglass_top_rounded, AppColors.ratingText, 'Pending');
    final hasCourseTitle = transaction.courseTitle?.trim().isNotEmpty ?? false;
    final title = hasCourseTitle
        ? transaction.courseTitle!.trim()
        : 'Order #${transaction.id}';
    final subtitleParts = <String>[
      if (hasCourseTitle) '#${transaction.id}',
      if (transaction.createdAt != null)
        transaction.createdAt!.toLocal().mmmddyyyyhhmma,
      label,
    ];

    return ListTile(
      onTap: () => context.pushNamed(
        AppRoutes.transactionDetail,
        pathParameters: {'id': '${transaction.id}'},
      ),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 20, color: tint),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitleParts.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      trailing: transaction.amount != null
          ? Text(
              rupees(transaction.amount!),
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            )
          : const Icon(Icons.chevron_right_rounded),
    );
  }
}
