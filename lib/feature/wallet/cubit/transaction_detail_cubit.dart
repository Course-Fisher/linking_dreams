import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'transaction_detail_state.dart';

/// Drives the transaction detail screen — the landing place for every
/// `transaction`-targeted notification (`transaction_initiated`,
/// `refund_approved`, `refund_rejected`).
///
/// Read-only: `GET /transactions/:id`, no mutation. Registered as a factory so
/// each opened screen fetches fresh — the row's status is exactly what the
/// notification is about, so a cached copy would defeat the point.
class TransactionDetailCubit extends AppCubit<TransactionDetailState> {
  TransactionDetailCubit(this._service) : super(const TransactionDetailState());

  final PaymentService _service;

  Future<void> load(int transactionId) async {
    emit(
      state.copyWith(
        status: TransactionDetailStatus.loading,
        transactionId: transactionId,
      ),
    );
    final result = await _service.fetchTransaction(transactionId);
    safeEmit(
      result.when(
        success: (transaction) => state.copyWith(
          status: TransactionDetailStatus.success,
          transaction: transaction,
        ),
        failure: (failure) => state.copyWith(
          status: TransactionDetailStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> refresh() async {
    final id = state.transactionId;
    if (id != null) await load(id);
  }
}
