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
/// 4. [retryPayment] → `POST /payments/:provider/initiate` for a fresh
///    attempt on the same pending order (never `intent` again — that 409s),
///    then re-opens the sheet.
class CheckoutCubit extends AppCubit<CheckoutState> {
  CheckoutCubit(this._service, this._esewa) : super(const CheckoutState());

  final PaymentService _service;
  final EsewaService _esewa;

  /// Brief settle window: the gateway s2s callback usually lands within
  /// seconds, so poll a few times before parking in `paymentPending`.
  static const int _pollAttempts = 4;
  static const Duration _pollInterval = Duration(seconds: 3);

  /// Kept for `initiate` retries — the order outlives failed attempts.
  int? _transactionId;

  /// The current attempt's `transaction_uuid`; changes on every retry.
  String? _providerRef;

  /// Shown on the eSewa sheet (the course title). Kept for retries.
  String _productName = 'Course enrollment';

  Future<void> startCheckout(int courseId, {String? productName}) async {
    if (state.isBusy) return;
    if (productName != null && productName.isNotEmpty) {
      _productName = productName;
    }
    safeEmit(const CheckoutState(status: CheckoutStatus.processing));

    final result = await _service.createEnrollmentIntent(courseId: courseId);
    if (isClosed) return;
    await result.when(
      success: (intent) async {
        if (!intent.requiresPayment) {
          safeEmit(const CheckoutState(status: CheckoutStatus.enrolled));
          return;
        }
        _transactionId = intent.transaction?.id;
        _providerRef = intent.payment!.providerRef;
        _openSheet(intent.payment!);
      },
      failure: (failure) => _handleIntentFailure(courseId, failure),
    );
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

  /// Finds this user's pending order for [courseId] and, if present, starts a
  /// fresh payment attempt on it (like [retryPayment], but for an order we only
  /// just recovered). Returns whether checkout was resumed.
  Future<bool> _resumePendingCheckout(int courseId) async {
    final result = await _service.fetchPendingTransactions();
    if (isClosed) return true; // cubit gone — nothing to emit; treat as handled
    final pending = _firstPendingFor(courseId, result.dataOrNull);
    if (pending == null) return false;

    _transactionId = pending.id;
    final initiated = await _service.initiatePayment(transactionId: pending.id);
    if (isClosed) return true;
    return initiated.when(
      success: (payment) {
        _providerRef = payment.providerRef;
        _openSheet(payment);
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
      onFailure: () => safeEmit(
        const CheckoutState(
          status: CheckoutStatus.paymentFailed,
          message: 'Payment failed. You were not charged.',
        ),
      ),
      onCancel: () => safeEmit(
        const CheckoutState(
          status: CheckoutStatus.paymentFailed,
          message: 'Payment cancelled.',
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
    safeEmit(const CheckoutState(status: CheckoutStatus.verifying));

    for (var attempt = 1; attempt <= _pollAttempts; attempt++) {
      final result = await _service.fetchPaymentStatus(
        providerRef: providerRef,
      );
      if (isClosed) return;

      final status = result.dataOrNull;
      if (status != null) {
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
    _transactionId = null;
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
    final transactionId = _transactionId;
    if (transactionId == null || state.isBusy) return;
    safeEmit(const CheckoutState(status: CheckoutStatus.processing));

    final result = await _service.initiatePayment(transactionId: transactionId);
    result.when(
      success: (payment) {
        _providerRef = payment.providerRef;
        _openSheet(payment);
      },
      failure: (failure) => safeEmit(
        CheckoutState(status: CheckoutStatus.failure, failure: failure),
      ),
    );
  }
}
