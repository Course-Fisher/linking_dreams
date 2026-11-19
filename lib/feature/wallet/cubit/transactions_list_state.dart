part of 'transactions_list_cubit.dart';

enum TransactionsListStatus { initial, loading, failure, success }

class TransactionsListState {
  const TransactionsListState({
    this.status = TransactionsListStatus.initial,
    this.transactions = const [],
    this.failure,
  });

  final TransactionsListStatus status;

  /// Newest first — see `TransactionsListCubit._byNewest`.
  final List<PaymentTransactionModel> transactions;
  final Failure? failure;

  TransactionsListState copyWith({
    TransactionsListStatus? status,
    List<PaymentTransactionModel>? transactions,
    Failure? failure,
  }) {
    return TransactionsListState(
      status: status ?? this.status,
      transactions: transactions ?? this.transactions,
      failure: failure ?? this.failure,
    );
  }
}
