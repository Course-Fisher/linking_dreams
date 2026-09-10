part of 'transaction_detail_cubit.dart';

enum TransactionDetailStatus { initial, loading, success, failure }

class TransactionDetailState {
  const TransactionDetailState({
    this.status = TransactionDetailStatus.initial,
    this.transactionId,
    this.courseId,
    this.transaction,
    this.refund,
    this.refundChecked = false,
    this.failure,
  });

  final TransactionDetailStatus status;

  /// Remembered so pull-to-refresh can re-fetch after a failure, when
  /// [transaction] is still null.
  final int? transactionId;

  /// The course the order belongs to. Known up-front when the screen was opened
  /// from a `transaction_completed` notification (which names the course, not
  /// the order), and used both to verify [transactionId] and to offer "View
  /// course" when nothing could be loaded.
  final int? courseId;

  final PaymentTransactionModel? transaction;

  /// The refund request filed against this order, when there is one. Null both
  /// before the lookup runs and when the order has none — [refundChecked]
  /// tells the two apart.
  final RefundModel? refund;

  /// Whether the refund lookup has finished (successfully or not). The refund
  /// section stays hidden until it has, so the card can't flicker from
  /// "request one" to "under review" a moment after the screen opens.
  final bool refundChecked;

  final Failure? failure;

  /// Whether this order can be refunded right now, and why not when it can't.
  /// Null while there's no order to judge.
  RefundEligibility? get refundEligibility {
    final order = transaction;
    if (order == null) return null;
    return RefundPolicy.evaluate(transaction: order, existing: refund);
  }

  TransactionDetailState copyWith({
    TransactionDetailStatus? status,
    int? transactionId,
    int? courseId,
    PaymentTransactionModel? transaction,
    RefundModel? refund,
    bool? refundChecked,
    Failure? failure,
  }) {
    return TransactionDetailState(
      status: status ?? this.status,
      transactionId: transactionId ?? this.transactionId,
      courseId: courseId ?? this.courseId,
      transaction: transaction ?? this.transaction,
      refund: refund ?? this.refund,
      refundChecked: refundChecked ?? this.refundChecked,
      failure: failure ?? this.failure,
    );
  }
}
