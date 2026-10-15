import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

class RefundRequestSheet extends StatefulWidget {
  const RefundRequestSheet({super.key, required this.transaction});

  final PaymentTransactionModel transaction;

  static Future<RefundModel?> show(
    BuildContext context, {
    required PaymentTransactionModel transaction,
  }) {
    return showModalBottomSheet<RefundModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BlocProvider<RefundRequestCubit>(
        create: (_) => locator<RefundRequestCubit>(),
        child: KeyboardAwareSheet(
          child: RefundRequestSheet(transaction: transaction),
        ),
      ),
    );
  }

  @override
  State<RefundRequestSheet> createState() => _RefundRequestSheetState();
}

class _RefundRequestSheetState extends State<RefundRequestSheet> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    context.read<RefundRequestCubit>().submit(
      transactionId: widget.transaction.id,
      reason: _reasonController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RefundRequestCubit, RefundRequestState>(
      listenWhen: (previous, current) =>
          current.status == RefundRequestStatus.failure &&
          current.reasonError == null,
      listener: (context, state) =>
          context.showSnackBar(state.failure!.displayMessage, isError: true),
      builder: (context, state) {
        final refund = state.refund;
        return AnimatedContentSwitcher(
          child: state.status == RefundRequestStatus.success && refund != null
              ? _RequestFiledView(
                  key: const ValueKey('filed'),
                  refund: refund,
                  onClose: () => Navigator.of(context).pop(refund),
                )
              : _RequestForm(
                  key: const ValueKey('form'),
                  transaction: widget.transaction,
                  controller: _reasonController,
                  state: state,
                  onSubmit: _submit,
                  onChanged: (_) =>
                      context.read<RefundRequestCubit>().clearFailure(),
                ),
        );
      },
    );
  }
}

class _RequestForm extends StatelessWidget {
  const _RequestForm({
    super.key,
    required this.transaction,
    required this.controller,
    required this.state,
    required this.onSubmit,
    required this.onChanged,
  });

  final PaymentTransactionModel transaction;
  final TextEditingController controller;
  final RefundRequestState state;
  final VoidCallback onSubmit;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final submitting = state.isSubmitting;
    // [KeyboardAwareSheet] keeps the sheet above the keyboard; this only
    // clears the gesture bar.
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
        AppConstants.spacingLg + context.sheetBottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Request a refund',
                  style: context.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                visualDensity: VisualDensity.compact,
                onPressed: submitting
                    ? null
                    : () => Navigator.of(context).pop(),
              ),
            ],
          ),
          _OrderLine(transaction: transaction),
          const SizedBox(height: AppConstants.spacingLg),
          Text(
            'Before you request',
            style: context.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          // The same rules the card outside was measured against, restated
          // here so nobody types a reason without having read them.
          const RefundCriteriaList(met: true),
          const SizedBox(height: AppConstants.spacingLg),
          Text(
            'Why are you requesting a refund?',
            style: context.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingXs),
          CustomTextField(
            controller: controller,
            hintText:
                'Tell us what happened — the more detail, the faster '
                'this is reviewed.',
            maxLines: 4,
            enabled: !submitting,
            keyboardType: TextInputType.multiline,
            onChanged: onChanged,
            inputFormatters: [
              LengthLimitingTextInputFormatter(RefundPolicy.maxReasonLength),
            ],
          ),
          if (state.reasonError != null) ...[
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              state.reasonError!,
              style: context.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          const _ReviewNote(),
          const SizedBox(height: AppConstants.spacingLg),
          CustomButton(
            text: 'Submit request',
            isLoading: submitting,
            onPressed: submitting ? null : onSubmit,
          ),
        ],
      ),
    );
  }
}

class _OrderLine extends StatelessWidget {
  const _OrderLine({required this.transaction});

  final PaymentTransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = transaction.courseTitle?.trim();
    return Text(
      [
        if (title != null && title.isNotEmpty) title,
        'Order #${transaction.id}',
        if (transaction.amount != null) rupees(transaction.amount),
      ].join(' · '),
      style: context.textTheme.bodySmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );
  }
}

class _ReviewNote extends StatelessWidget {
  const _ReviewNote();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: colors.primary),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Text(
              RefundPolicy.reviewNote,
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestFiledView extends StatelessWidget {
  const _RequestFiledView({
    super.key,
    required this.refund,
    required this.onClose,
  });

  final RefundModel refund;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingLg,
        AppConstants.spacingLg,
        AppConstants.spacingLg + context.sheetBottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.assignment_turned_in_rounded,
            size: 40,
            color: colors.primary,
          ),
          const SizedBox(height: AppConstants.spacingMd),
          Text(
            'Refund requested',
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            'Your request is with our team. They\'ll review it and contact you '
            'on your registered phone or email — you\'ll also get a '
            'notification here the moment there\'s a decision.',
            textAlign: TextAlign.center,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          CustomButton(text: 'Done', onPressed: onClose),
        ],
      ),
    );
  }
}

class RefundCriteriaList extends StatelessWidget {
  const RefundCriteriaList({super.key, required this.met});

  final bool met;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = met
        ? AppColors.successColor(context)
        : colors.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final rule in RefundPolicy.criteria)
          Padding(
            padding: const EdgeInsets.only(bottom: AppConstants.spacingXs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  met
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 16,
                  color: tint,
                ),
                const SizedBox(width: AppConstants.spacingSm),
                Expanded(
                  child: Text(
                    rule,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
