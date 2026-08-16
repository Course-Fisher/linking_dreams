import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'transactions_list_state.dart';

/// Drives the "My Transactions" screen — every order the student has ever
/// placed (`GET /transactions`), newest first. Tapping a row opens
/// [TransactionDetailScreen] by id, which re-fetches the single order fresh
/// (`GET /transactions/:id`) rather than reusing the row from this list.
class TransactionsListCubit extends AppCubit<TransactionsListState> {
  TransactionsListCubit(this._service) : super(const TransactionsListState());

  final PaymentService _service;

  Future<void> load() async {
    emit(state.copyWith(status: TransactionsListStatus.loading));
    final result = await _service.fetchMyTransactions();
    safeEmit(
      result.when(
        success: (transactions) => state.copyWith(
          status: TransactionsListStatus.success,
          transactions: [...transactions]..sort(_byNewest),
        ),
        failure: (failure) => state.copyWith(
          status: TransactionsListStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> refresh() => load();

  static int _byNewest(PaymentTransactionModel a, PaymentTransactionModel b) {
    final aAt = a.createdAt, bAt = b.createdAt;
    if (aAt != null && bAt != null) return bAt.compareTo(aAt);
    return b.id.compareTo(a.id);
  }
}
