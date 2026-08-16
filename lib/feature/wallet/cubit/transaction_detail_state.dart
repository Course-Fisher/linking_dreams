part of 'transaction_detail_cubit.dart';

enum TransactionDetailStatus { initial, loading, success, failure }

class TransactionDetailState {
  const TransactionDetailState({
    this.status = TransactionDetailStatus.initial,
    this.transactionId,
    this.transaction,
    this.failure,
  });

  final TransactionDetailStatus status;

  /// Remembered so pull-to-refresh can re-fetch after a failure, when
  /// [transaction] is still null.
  final int? transactionId;
  final PaymentTransactionModel? transaction;
  final Failure? failure;

  TransactionDetailState copyWith({
    TransactionDetailStatus? status,
    int? transactionId,
    PaymentTransactionModel? transaction,
    Failure? failure,
  }) {
    return TransactionDetailState(
      status: status ?? this.status,
      transactionId: transactionId ?? this.transactionId,
      transaction: transaction ?? this.transaction,
      failure: failure ?? this.failure,
    );
  }
}
