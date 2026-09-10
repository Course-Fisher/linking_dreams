import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'refund_request_state.dart';

/// Files one refund request (`POST /refunds`) and nothing else.
///
/// Short-lived and single-shot: it's created for the request sheet, reaches
/// [RefundRequestStatus.success] once, and the sheet then hands the created
/// [RefundModel] back so the payment screen can show it. Registered as a
/// factory — a second request needs a second sheet.
class RefundRequestCubit extends AppCubit<RefundRequestState> {
  RefundRequestCubit(this._service) : super(const RefundRequestState());

  final RefundService _service;

  /// Submits the request. Rejects a too-short/too-long [reason] here rather
  /// than spending a round trip on a body the API will refuse anyway.
  Future<void> submit({
    required int transactionId,
    required String reason,
  }) async {
    if (state.status == RefundRequestStatus.submitting) return;

    final invalid = RefundPolicy.validateReason(reason);
    if (invalid != null) {
      safeEmit(
        state.copyWith(
          status: RefundRequestStatus.failure,
          failure: Failure.validation(
            errors: {
              'reason': [invalid],
            },
            message: invalid,
          ),
        ),
      );
      return;
    }

    emit(const RefundRequestState(status: RefundRequestStatus.submitting));
    final result = await _service.requestRefund(
      transactionId: transactionId,
      reason: reason,
    );
    if (isClosed) return;
    safeEmit(
      result.when(
        success: (refund) => RefundRequestState(
          status: RefundRequestStatus.success,
          // The API may echo the refund without its order; either way the
          // screen needs to know which order this belongs to.
          refund: refund.transactionId == null
              ? RefundModel(
                  id: refund.id,
                  status: refund.status,
                  transactionId: transactionId,
                  reason: refund.reason ?? reason.trim(),
                  amount: refund.amount,
                  adminRemarks: refund.adminRemarks,
                  createdAt: refund.createdAt,
                  reviewedAt: refund.reviewedAt,
                )
              : refund,
        ),
        failure: (f) =>
            RefundRequestState(status: RefundRequestStatus.failure, failure: f),
      ),
    );
  }

  /// Clears a failed attempt so the form is editable again without carrying a
  /// stale error under the field.
  void clearFailure() {
    if (state.status != RefundRequestStatus.failure) return;
    safeEmit(const RefundRequestState());
  }
}
