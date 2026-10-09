import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// Read-only view of one payment/order — where every payment notification lands
/// (`transaction_initiated`, `transaction_completed`, `refund_approved`,
/// `refund_rejected`).
///
/// Opened one of two ways: by order id (`/transactions/:id`), or by course
/// (`/transactions/course/:courseId`) when the notification named the course
/// instead of the order. Passing both makes [courseId] a cross-check on a
/// candidate id — see [TransactionDetailCubit.load].
///
/// Read-only in both senses: it isn't a checkout surface (retrying a failed
/// payment goes through the course's own enroll flow — `POST
/// /enrollments/intent` 409-recovery), and it doesn't route on to the course
/// either. The course is named here as context for the order, not as a way in;
/// the one exception is [_TransactionFailure], where opening the course is all
/// that's left when the order itself can't be shown.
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
              return _TransactionBody(
                transaction: transaction,
                refund: state.refund,
                refundChecked: state.refundChecked,
              );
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
          // Vertical only — the screen's side gutter comes from the wrapper.
          padding: const EdgeInsets.only(bottom: AppConstants.spacingLg),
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
  const _TransactionBody({
    required this.transaction,
    required this.refundChecked,
    this.refund,
  });

  final PaymentTransactionModel transaction;

  /// The refund request filed against this order, if any.
  final RefundModel? refund;

  /// Whether the refund lookup has finished. The refund block waits for it so
  /// it can't render "request one" and then flip to "under review" a beat
  /// later.
  final bool refundChecked;

  @override
  Widget build(BuildContext context) {
    final hasCourseTitle = transaction.courseTitle?.trim().isNotEmpty ?? false;
    return ListView(
      // No horizontal padding: BaseScaffoldWrapper already insets the screen,
      // and adding a second gutter here squeezed every card by 32px a side.
      padding: const EdgeInsets.fromLTRB(
        0,
        AppConstants.spacingMd,
        0,
        // Clearance for the customer-care button every BaseScaffoldWrapper
        // docks bottom-right — without it the last card's actions sit under it.
        AppConstants.spacingXl * 3,
      ),
      children: [
        FadeSlideIn(child: _StatusHero(transaction: transaction)),
        if (hasCourseTitle) ...[
          const SizedBox(height: AppConstants.spacingMd),
          FadeSlideIn(
            delay: const Duration(milliseconds: 70),
            child: _CourseCard(transaction: transaction),
          ),
        ],
        const SizedBox(height: AppConstants.spacingLg),
        const _SectionLabel('Payment details'),
        const SizedBox(height: AppConstants.spacingSm),
        _LedgerCard(rows: _ledgerRows),
        if (transaction.invoiceAvailable) ...[
          const SizedBox(height: AppConstants.spacingMd),
          _InvoiceDownloadButton(transactionId: transaction.id),
        ],
        // Manual (QR) checkout only — the student's uploaded proof and, once
        // staff attach one, the official invoice. Both are signed,
        // time-limited image URLs, previewable and downloadable in place.
        if (_hasProof || _hasInvoice) ...[
          const SizedBox(height: AppConstants.spacingLg),
          const _SectionLabel('Bills & proof'),
          const SizedBox(height: AppConstants.spacingSm),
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
                  if (_hasProof && _hasInvoice) ...[
                    const SizedBox(height: AppConstants.spacingMd),
                    Divider(height: 1, color: context.colors.outlineVariant),
                    const SizedBox(height: AppConstants.spacingMd),
                  ],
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
          const SizedBox(height: AppConstants.spacingLg),
          const _SectionLabel('Notes'),
          const SizedBox(height: AppConstants.spacingSm),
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
        // Last, because it's the one thing on this screen that acts on the
        // order rather than describing it.
        if (refundChecked)
          RefundSection(transaction: transaction, refund: refund),
      ],
    );
  }

  /// The itemised record, in the order a receipt reads: what it is, when it
  /// happened, then what it cost.
  List<_LedgerRow> get _ledgerRows => [
    (label: 'Order', value: '#${transaction.id}', strong: false),
    if (transaction.createdAt != null)
      (
        label: 'Placed',
        value: transaction.createdAt!.toLocal().mmmddyyyyhhmma,
        strong: false,
      ),
    if (transaction.reviewedAt != null)
      (
        label: 'Reviewed',
        value: transaction.reviewedAt!.toLocal().mmmddyyyyhhmma,
        strong: false,
      ),
    if (transaction.originalAmount != null)
      (
        label: 'Price',
        value: rupees(transaction.originalAmount),
        strong: false,
      ),
    if (_hasDiscount)
      (
        label: 'Discount',
        value: '- ${rupees(transaction.discountAmount)}',
        strong: false,
      ),
    if (transaction.amount != null)
      (label: 'Paid amount', value: rupees(transaction.amount), strong: true),
  ];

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
}

/// The course this order is for, named straight from the order row
/// (`course.title`). Context only — this screen is reached *from* the course,
/// so routing back into it would just loop the student around.
class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.transaction});

  final PaymentTransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CustomCard(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Course',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    transaction.courseTitle!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.25,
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

/// "Download invoice" — fetches the PDF and hands it to the system share
/// sheet, which is where "save to Files" / "open in a PDF reader" live.
///
/// The invoice is served behind the session token, so it can't simply be
/// opened as a link in the browser the way a signed image URL can.
class _InvoiceDownloadButton extends StatefulWidget {
  const _InvoiceDownloadButton({required this.transactionId});

  final int transactionId;

  @override
  State<_InvoiceDownloadButton> createState() => _InvoiceDownloadButtonState();
}

class _InvoiceDownloadButtonState extends State<_InvoiceDownloadButton> {
  bool _busy = false;

  Future<void> _download() async {
    if (_busy) return;
    // Read before the await: iPad anchors its share popover to these bounds.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _busy = true);
    final result = await context
        .read<TransactionDetailCubit>()
        .downloadInvoice();
    if (!mounted) return;
    setState(() => _busy = false);

    final bytes = result.dataOrNull;
    if (bytes == null) {
      context.showSnackBar(
        result.when(
          success: (_) => "Couldn't download the invoice",
          failure: (f) => f.displayMessage,
        ),
        isError: true,
      );
      return;
    }
    final name = 'invoice-${widget.transactionId}.pdf';
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/pdf', name: name),
          ],
          fileNameOverrides: [name],
          sharePositionOrigin: origin,
        ),
      );
    } catch (e, st) {
      AppLogger.e(
        'Invoice share failed',
        name: 'WALLET',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        context.showSnackBar("Couldn't open the invoice", isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return CustomButton.outlined(
      text: 'Download invoice',
      icon: const Icon(Icons.download_rounded, size: 18),
      isLoading: _busy,
      onPressed: _busy ? null : _download,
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

/// The one thing worth reading first: what happened to the money, and how much
/// of it there was.
///
/// Status colours follow the notification list — green for money that went
/// through, red for failed/rejected, amber for still-pending — and the whole
/// panel is tinted to match, so the outcome is legible before a single word is
/// read.
class _StatusHero extends StatelessWidget {
  const _StatusHero({required this.transaction});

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
        // A rejected proof arrives as `status: failed` — say what actually
        // happened rather than letting it read as a gateway failure.
        : transaction.isRejected
        ? (Icons.money_off_rounded, colors.error, 'Rejected')
        : transaction.isFailed
        ? (Icons.money_off_rounded, colors.error, 'Failed')
        : transaction.isAwaitingReview
        ? (Icons.hourglass_top_rounded, AppColors.ratingText, 'In review')
        : transaction.isAwaitingProof
        ? (Icons.upload_file_rounded, AppColors.ratingText, 'Awaiting proof')
        : transaction.isPending
        ? (Icons.hourglass_top_rounded, AppColors.ratingText, 'Pending')
        : transaction.isRefunded
        ? (
            Icons.assignment_return_rounded,
            AppColors.successColor(context),
            'Refunded',
          )
        // A status this build doesn't know still renders — shown verbatim
        // rather than mapped to a guess.
        : (
            Icons.receipt_long_rounded,
            colors.onSurfaceVariant,
            transaction.status,
          );
    final amount = transaction.amount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingLg,
      ),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppConstants.radius + 8),
        border: Border.all(color: tint.withValues(alpha: 0.20)),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: tint.withValues(alpha: 0.18), width: 3),
            ),
            child: Icon(icon, size: 26, color: tint),
          ),
          const SizedBox(height: AppConstants.spacingSm + 2),
          Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            style: context.textTheme.labelMedium?.copyWith(
              color: tint,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          if (amount != null) ...[
            const SizedBox(height: AppConstants.spacingXs),
            // The headline figure — the question this screen is opened to
            // answer, so it outweighs the itemised copy of it further down.
            Text(
              rupees(amount),
              textAlign: TextAlign.center,
              style: context.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One line of the itemised record. A record rather than a class so the body
/// can assemble the list conditionally and hand it over in one piece.
typedef _LedgerRow = ({String label, String value, bool strong});

/// The itemised record, hairline-ruled so a long column of label/value pairs
/// stays scannable instead of blurring together.
class _LedgerCard extends StatelessWidget {
  const _LedgerCard({required this.rows});

  final List<_LedgerRow> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CustomCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingXs,
        ),
        child: Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: 0.7),
                ),
              _DetailRow(row: row),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.row});

  final _LedgerRow row;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingSm + 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            row.label,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: AppConstants.spacingMd),
          Expanded(
            child: Text(
              row.value,
              textAlign: TextAlign.right,
              style: row.strong
                  ? context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    )
                  : context.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The heading over each card, matching how the rest of the app labels a group
/// of related rows.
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
