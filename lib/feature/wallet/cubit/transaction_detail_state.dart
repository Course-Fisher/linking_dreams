part of 'transaction_detail_cubit.dart';

enum TransactionDetailStatus { initial, loading, success, failure }

class TransactionDetailState {
  const TransactionDetailState({
    this.status = TransactionDetailStatus.initial,
    this.transactionId,
    this.courseId,
    this.transaction,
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
  final Failure? failure;

  TransactionDetailState copyWith({
    TransactionDetailStatus? status,
    int? transactionId,
    int? courseId,
    PaymentTransactionModel? transaction,
    Failure? failure,
  }) {
    return TransactionDetailState(
      status: status ?? this.status,
      transactionId: transactionId ?? this.transactionId,
      courseId: courseId ?? this.courseId,
      transaction: transaction ?? this.transaction,
      failure: failure ?? this.failure,
    );
  }
}
