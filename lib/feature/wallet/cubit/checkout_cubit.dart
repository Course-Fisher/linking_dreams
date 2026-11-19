import 'package:flutter/foundation.dart' show kDebugMode;

import '../../../config/env/index.dart';
import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'checkout_state.dart';

/// Orchestrates the eSewa **Mobile SDK** checkout (docs/payment_mobile.md).
/// Everything runs under `provider: "esewa_sdk"` — mixing in web's `esewa`
/// verifies against the wrong product and fails real payments.
///
/// 1. [startCheckout] → `POST /enrollments/intent { provider: "esewa_sdk" }`.
///    No `payment` in the response → free path, already enrolled, done.
///    Otherwise run the SDK with the server-provided config.
/// 2. The SDK reports success/failure/cancel. We [confirmPayment] on **all
///    three** — the SDK's word is only a signal, not authoritative either way.
/// 3. [confirmPayment] polls `GET /payments/esewa_sdk/status/:providerRef`
///    until access is granted, the payment failed, or we park in pending.
/// 4. [retryPayment] opens a NEW attempt on the SAME order via
///    `POST /payments/esewa_sdk/initiate { transactionId }` — never re-`intent`
///    (that 409s on the still-pending order).
class CheckoutCubit extends AppCubit<CheckoutState> {
  CheckoutCubit(this._service, this._esewa) : super(const CheckoutState());

  final PaymentService _service;
  final EsewaService _esewa;

  /// Brief settle window: the gateway s2s callback usually lands within
  /// seconds, so poll a few times before parking in `paymentPending`.
  static const int _pollAttempts = 4;
  static const Duration _pollInterval = Duration(seconds: 3);

  /// The order id — retries (`initiate`) reuse it. Set from the intent.
  int? _transactionId;

  /// The current attempt's `providerRef` (the SDK config's `productId`);
  /// changes on every retry.
  String? _providerRef;

  Future<void> startCheckout(
    int courseId, {
    String? productName,
    String? couponCode,
    List<int>? bundleIds,
  }) async {
    if (state.isBusy) return;
    safeEmit(const CheckoutState(status: CheckoutStatus.processing));

    final result = await _service.createEnrollmentIntent(
      courseId: courseId,
      couponCode: couponCode,
      bundleIds: bundleIds,
    );
    if (isClosed) return;
    await result.when(
      success: (intent) async => _handleIntentSuccess(intent),
      failure: (failure) => _handleIntentFailure(courseId, failure),
    );
  }

  /// `intent` succeeded — no `payment` means the free path already enrolled;
  /// otherwise run the SDK for the returned config.
  void _handleIntentSuccess(EnrollmentIntentResult intent) {
    if (!intent.requiresPayment) {
      safeEmit(const CheckoutState(status: CheckoutStatus.enrolled));
      return;
    }
    _transactionId = intent.transaction?.id;
    _openSheet(intent.payment!);
  }

  /// `intent` failed. A **409** is two different situations wearing one status
  /// code, and the pending-order lookup is what tells them apart:
  ///
  /// * a *pending* order the user abandoned earlier, whose id the 409 body
  ///   doesn't carry — recover it from `/transactions/my` and resume payment
  ///   via `initiate`, or re-tapping "Enroll" just 409s forever;
  /// * **no** pending order — then the conflict is that the student already
  ///   owns the course, which is [CheckoutStatus.alreadyEnrolled], not a
  ///   failure. Showing the raw server message here ("Already enrolled in this
  ///   course", in red, under an "Enroll" button) is how the screen used to
  ///   dead-end a student who was simply already in.
  ///
  /// A lookup that itself *fails* proves nothing either way, so it falls
  /// through to the original failure rather than guessing.
  Future<void> _handleIntentFailure(int courseId, Failure failure) async {
    if (failure is ServerFailure &&
        failure.statusCode == 409 &&
        !isInstallmentOrderConflict(failure)) {
      switch (await _resumePendingCheckout(courseId)) {
        case EnrollmentConflict.resumed:
          return;
        case EnrollmentConflict.noPendingOrder:
          // Keep the server's 409: its message is what the screen shows. The
          // app doesn't decide "already enrolled" on its own.
          safeEmit(
            CheckoutState(
              status: CheckoutStatus.alreadyEnrolled,
              failure: failure,
            ),
          );
          return;
        case EnrollmentConflict.lookupFailed:
          break;
      }
    }
    safeEmit(CheckoutState(status: CheckoutStatus.failure, failure: failure));
  }

  /// Finds this user's pending order for [courseId] and, if present, resumes
  /// it by opening a fresh attempt via `initiate`.
  Future<EnrollmentConflict> _resumePendingCheckout(int courseId) async {
    final result = await _service.fetchPendingTransactions();
    // Cubit gone — nothing to emit; report "resumed" so no one emits either.
    if (isClosed) return EnrollmentConflict.resumed;
    if (result.isFailure) return EnrollmentConflict.lookupFailed;
    final pending = _firstPendingFor(courseId, result.dataOrNull);
    if (pending == null) return EnrollmentConflict.noPendingOrder;
    await _initiate(pending.id);
    return EnrollmentConflict.resumed;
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

  /// Opens a **new** SDK attempt on [transactionId] via `initiate`, then runs
  /// it. Used for retries and to resume a recovered pending order.
  Future<void> _initiate(int transactionId) async {
    _transactionId = transactionId;
    final result = await _service.initiatePayment(transactionId: transactionId);
    if (isClosed) return;
    result.when(
      success: _openSheet,
      failure: (failure) => safeEmit(
        CheckoutState(status: CheckoutStatus.failure, failure: failure),
      ),
    );
  }

  /// Runs the native eSewa SDK for [payment]. Verification always runs
  /// server-side afterwards, and we poll on success, failure AND cancel — the
  /// SDK's callback isn't authoritative in either direction.
  void _openSheet(EsewaSdkPayment payment) {
    _providerRef = payment.providerRef;
    safeEmit(
      CheckoutState(status: CheckoutStatus.awaitingGateway, payment: payment),
    );
    _esewa.pay(
      payment: payment,
      onSuccess: (_) => confirmPayment(),
      onFailure: (_) => confirmPayment(),
      onCancel: (_) => confirmPayment(),
    );
  }

  Future<void> confirmPayment() async {
    final providerRef = _providerRef;
    // Runs *from* the SDK callbacks (awaitingGateway) or the "check again"
    // button (paymentPending), so we can't bail on `isBusy` — only guard
    // against a poll that's already in flight.
    if (providerRef == null || state.status == CheckoutStatus.verifying) return;
    AppLogger.i(
      'Verify: GET /payments/esewa_sdk/status/$providerRef',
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
        // Still pending — "keep waiting", never a failure. Poll again.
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

  /// Debug-only: opens the eSewa sheet with dummy SDK config (test creds from
  /// [AppConfig]) so the native sheet can be exercised without a real
  /// backend-created order. The status poll won't find a matching payment —
  /// this only checks that the SDK sheet launches.
  void debugOpenEsewaBypassIntent() {
    if (!kDebugMode || state.isBusy) return;
    final config = AppConfig.instance;
    _openSheet(
      EsewaSdkPayment(
        provider: 'esewa_sdk',
        environment: config.isProduction ? 'live' : 'test',
        clientId: config.esewaClientId,
        secretId: config.esewaSecretId,
        productId: 'debug-${DateTime.now().millisecondsSinceEpoch}',
        productName: 'Debug course',
        productPrice: '10',
      ),
    );
  }

  Future<void> retryPayment() async {
    final transactionId = _transactionId;
    // Retry opens a fresh attempt on the SAME order (`initiate`) — re-calling
    // `intent` would 409 on the still-pending order.
    if (transactionId == null || state.isBusy) return;
    safeEmit(const CheckoutState(status: CheckoutStatus.processing));
    await _initiate(transactionId);
  }
}
