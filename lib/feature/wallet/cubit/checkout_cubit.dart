import 'package:flutter/foundation.dart' show kDebugMode;

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'checkout_state.dart';

/// Orchestrates checkout exactly as docs/payment_api.md prescribes, but opens
/// the **native eSewa SDK sheet** instead of a WebView:
///
/// 1. [startCheckout] → `POST /enrollments/intent`. No `payment` in the
///    response → enrolled (free path), done. Otherwise open the native sheet
///    for the server-created transaction.
/// 2. The eSewa SDK reports success/failure/cancel via callbacks. On success
///    we [confirmPayment] — the SDK callback is only a trigger to verify.
/// 3. [confirmPayment] polls the authoritative status endpoint until access
///    is granted, the payment failed, or we give up for now.
/// 4. [retryPayment] re-calls `intent` for the same course — it's idempotent
///    for a pending order, returning a fresh payment form — then re-opens
///    the sheet.
class CheckoutCubit extends AppCubit<CheckoutState> {
  CheckoutCubit(this._service, this._esewa) : super(const CheckoutState());

  final PaymentService _service;
  final EsewaService _esewa;

  /// Brief settle window: the gateway s2s callback usually lands within
  /// seconds, so poll a few times before parking in `paymentPending`.
  static const int _pollAttempts = 4;
  static const Duration _pollInterval = Duration(seconds: 3);

  /// Kept for retries — `intent` is called again on the same course.
  int? _courseId;

  /// The current attempt's `transaction_uuid`; changes on every retry.
  String? _providerRef;

  /// Shown on the eSewa sheet (the course title). Kept for retries.
  String _productName = 'Course enrollment';

  Future<void> startCheckout(int courseId, {String? productName}) async {
    if (state.isBusy) return;
    if (productName != null && productName.isNotEmpty) {
      _productName = productName;
    }
    _courseId = courseId;
    safeEmit(const CheckoutState(status: CheckoutStatus.processing));

    final result = await _service.createEnrollmentIntent(courseId: courseId);
    if (isClosed) return;
    await result.when(
      success: (intent) async => _handleIntentSuccess(intent),
      failure: (failure) => _handleIntentFailure(courseId, failure),
    );
  }

  /// `intent` succeeded — no `payment` means the free path already enrolled;
  /// otherwise open the native sheet for the returned gateway form.
  void _handleIntentSuccess(EnrollmentIntentResult intent) {
    if (!intent.requiresPayment) {
      safeEmit(const CheckoutState(status: CheckoutStatus.enrolled));
      return;
    }
    _providerRef = intent.payment!.providerRef;
    _openSheet(intent.payment!);
  }

  /// `intent` failed. A **409** means the order already exists — most often a
  /// *pending* one the user abandoned earlier, whose id the 409 body doesn't
  /// carry. Rather than dead-end (re-tapping "Enroll" just 409s again), recover
  /// that order from `/transactions/my` and resume payment. Any other failure —
  /// or an un-recoverable 409 (e.g. the course is already fully owned) — surfaces
  /// normally so the UI can show it.
  Future<void> _handleIntentFailure(int courseId, Failure failure) async {
    if (failure is ServerFailure && failure.statusCode == 409) {
      if (await _resumePendingCheckout(courseId)) return;
    }
    safeEmit(CheckoutState(status: CheckoutStatus.failure, failure: failure));
  }

  /// Finds this user's pending order for [courseId] and, if present, resumes
  /// it by re-calling `intent` (idempotent for a pending order — returns a
  /// fresh payment form). Returns whether checkout was resumed.
  Future<bool> _resumePendingCheckout(int courseId) async {
    final result = await _service.fetchPendingTransactions();
    if (isClosed) return true; // cubit gone — nothing to emit; treat as handled
    final pending = _firstPendingFor(courseId, result.dataOrNull);
    if (pending == null) return false;

    final retried = await _service.createEnrollmentIntent(courseId: courseId);
    if (isClosed) return true;
    return retried.when(
      success: (intent) {
        _handleIntentSuccess(intent);
        return true;
      },
      failure: (_) => false,
    );
  }

  PaymentTransactionModel? _firstPendingFor(
    int courseId,
    List<PaymentTransactionModel>? transactions,
  ) {
    for (final t in transactions ?? const <PaymentTransactionModel>[]) {
      if (t.courseId == courseId && t.status == 'pending') return t;
    }
    return null;
  }

  /// In debug, appends the raw gateway [reason] to the user-facing [base] copy
  /// so the eSewa failure/cancel cause is visible on-device; in release the
  /// friendly copy stands alone.
  String _withReason(String base, String reason) =>
      kDebugMode && reason.isNotEmpty ? '$base  [eSewa: $reason]' : base;

  /// Launches the native eSewa sheet for [payment]. Verification always runs
  /// server-side afterwards — the SDK success callback is never trusted alone.
  void _openSheet(GatewayPaymentModel payment) {
    safeEmit(
      CheckoutState(status: CheckoutStatus.awaitingGateway, payment: payment),
    );
    _esewa.pay(
      request: EsewaPaymentRequest.fromGateway(
        payment,
        productName: _productName,
      ),
      onSuccess: (_) => confirmPayment(),
      onFailure: (reason) => safeEmit(
        CheckoutState(
          status: CheckoutStatus.paymentFailed,
          message: _withReason('Payment failed. You were not charged.', reason),
        ),
      ),
      onCancel: (reason) => safeEmit(
        CheckoutState(
          status: CheckoutStatus.paymentFailed,
          message: _withReason('Payment cancelled.', reason),
        ),
      ),
    );
  }

  Future<void> confirmPayment() async {
    final providerRef = _providerRef;
    // Runs *from* the open sheet (awaitingGateway) or the "check again" button
    // (paymentPending), so we can't bail on `isBusy` — only guard against a
    // poll that's already in flight.
    if (providerRef == null || state.status == CheckoutStatus.verifying) return;
    // Debug: the value queried here is the `transaction_uuid` (providerRef) —
    // NOT eSewa's success refId (that's `providerTxnId`, returned in the body).
    AppLogger.i(
      'Verify: GET /payments/esewa/status/$providerRef',
      name: 'ESEWA',
    );
    safeEmit(const CheckoutState(status: CheckoutStatus.verifying));

    for (var attempt = 1; attempt <= _pollAttempts; attempt++) {
      final result = await _service.fetchPaymentStatus(
        providerRef: providerRef,
      );
      if (isClosed) return;

      final status = result.dataOrNull;
      if (status != null) {
        AppLogger.i(
          'Status poll $attempt/$_pollAttempts: accessGranted='
          '${status.accessGranted} payment=${status.paymentStatus} '
          'providerTxnId=${status.providerTxnId}',
          name: 'ESEWA',
        );
        if (status.accessGranted) {
          safeEmit(const CheckoutState(status: CheckoutStatus.unlocked));
          return;
        }
        if (status.isFailed) {
          safeEmit(const CheckoutState(status: CheckoutStatus.paymentFailed));
          return;
        }
        // Still pending — wait and poll again.
      } else if (attempt == _pollAttempts) {
        // Verification call itself kept failing (network blip etc.) — the
        // poll is idempotent, so just invite the user to check again.
        final failure = (result as ResultFailure<PaymentStatusModel>).failure;
        safeEmit(
          CheckoutState(
            status: CheckoutStatus.paymentPending,
            message: failure.displayMessage,
          ),
        );
        return;
      }
      if (attempt < _pollAttempts) await Future<void>.delayed(_pollInterval);
    }

    safeEmit(
      const CheckoutState(
        status: CheckoutStatus.paymentPending,
        message: 'Payment is still processing. Check again in a moment.',
      ),
    );
  }

  /// Debug-only: skips `POST /enrollments/intent` and opens the eSewa sheet
  /// with dummy gateway fields, so the native SDK can be exercised without a
  /// real backend-created transaction. `confirmPayment`'s status poll won't
  /// find a matching order — this only tests that the SDK sheet opens.
  void debugOpenEsewaBypassIntent() {
    if (!kDebugMode || state.isBusy) return;
    _openSheet(
      GatewayPaymentModel(
        provider: 'esewa',
        method: 'POST',
        url: '',
        fields: {
          'transaction_uuid': 'debug-${DateTime.now().millisecondsSinceEpoch}',
          'total_amount': '10',
        },
      ),
    );
  }

  Future<void> retryPayment() async {
    final courseId = _courseId;
    if (courseId == null || state.isBusy) return;
    safeEmit(const CheckoutState(status: CheckoutStatus.processing));

    final result = await _service.createEnrollmentIntent(courseId: courseId);
    result.when(
      success: (intent) => _handleIntentSuccess(intent),
      failure: (failure) => safeEmit(
        CheckoutState(status: CheckoutStatus.failure, failure: failure),
      ),
    );
  }
}
