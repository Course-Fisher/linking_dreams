import 'dart:io';

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'manual_checkout_state.dart';

/// Orchestrates manual (QR) checkout — a second checkout path alongside
/// eSewa where the student pays a platform QR code out-of-band, uploads proof
/// + a phone number, and waits for an admin to approve it. No gateway
/// round-trip, no push/webhook.
///
/// 1. [startCheckout] → `POST /enrollments/intent { provider: "manual" }`.
///    No `payment` in the response (unlike eSewa) — the order (`transaction`)
///    is enough; fetch the platform QR and show the upload form.
/// 2. The student pays externally, then [submitProof] uploads the screenshot
///    + phone number via `POST /transactions/:id/payment-proof`. The
///    transaction stays `pending` — proof submitted ≠ approved.
/// 3. There's no authoritative status poll to run here: the course's own
///    `myEnrollmentStatus` (`payment_pending` → `active`/none) already drives
///    the "Check payment status" affordance on the course detail CTA, exactly
///    like eSewa's pending path — an admin approval flips that status without
///    this cubit's involvement.
class ManualCheckoutCubit extends AppCubit<ManualCheckoutState> {
  ManualCheckoutCubit(this._paymentService, this._manualService)
    : super(const ManualCheckoutState());

  final PaymentService _paymentService;
  final ManualPaymentService _manualService;

  Future<void> startCheckout(
    int courseId, {
    String? couponCode,
    List<int>? bundleIds,
  }) async {
    if (state.isBusy) return;
    safeEmit(
      const ManualCheckoutState(status: ManualCheckoutStatus.processing),
    );

    final result = await _paymentService.createEnrollmentIntent(
      courseId: courseId,
      couponCode: couponCode,
      provider: 'manual',
      bundleIds: bundleIds,
    );
    if (isClosed) return;
    await result.when(
      success: (intent) => _handleIntentSuccess(intent),
      failure: (failure) => _handleIntentFailure(courseId, failure),
    );
  }

  /// `intent` succeeded. The docs' manual-provider response never carries a
  /// `payment` field — [EnrollmentIntentResult.isFree] is the real branch:
  /// free (already enrolled) vs. paid (needs the QR + proof flow).
  Future<void> _handleIntentSuccess(EnrollmentIntentResult intent) async {
    if (intent.isFree) {
      safeEmit(
        const ManualCheckoutState(status: ManualCheckoutStatus.enrolled),
      );
      return;
    }
    final transaction = intent.transaction;
    if (transaction == null) {
      safeEmit(
        ManualCheckoutState(
          status: ManualCheckoutStatus.failure,
          failure: const Failure.unknown(
            'Could not start manual checkout. Please try again.',
          ),
        ),
      );
      return;
    }
    await _loadQrAndAwaitProof(transaction);
  }

  /// `intent` failed. A 409 is read exactly as it is on eSewa's path (see
  /// [EnrollmentConflict]): a pending order means recover it from
  /// `/transactions/my` (its id isn't in the 409 body) and resume the manual
  /// flow on it; *no* pending order means the student already holds the
  /// course, which is not an error to show them in red.
  Future<void> _handleIntentFailure(int courseId, Failure failure) async {
    if (failure is ServerFailure &&
        failure.statusCode == 409 &&
        !isInstallmentOrderConflict(failure)) {
      switch (await _resumePendingCheckout(courseId)) {
        case EnrollmentConflict.resumed:
          return;
        case EnrollmentConflict.noPendingOrder:
          // Keep the server's 409: its message is what the screen shows.
          safeEmit(
            ManualCheckoutState(
              status: ManualCheckoutStatus.alreadyEnrolled,
              failure: failure,
            ),
          );
          return;
        case EnrollmentConflict.lookupFailed:
          break;
      }
    }
    safeEmit(
      ManualCheckoutState(
        status: ManualCheckoutStatus.failure,
        failure: failure,
      ),
    );
  }

  Future<EnrollmentConflict> _resumePendingCheckout(int courseId) async {
    final result = await _paymentService.fetchPendingTransactions();
    // Cubit gone — nothing to emit; report "resumed" so no one emits either.
    if (isClosed) return EnrollmentConflict.resumed;
    if (result.isFailure) return EnrollmentConflict.lookupFailed;
    final pending = _firstPendingFor(courseId, result.dataOrNull);
    if (pending == null) return EnrollmentConflict.noPendingOrder;
    await _loadQrAndAwaitProof(pending);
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

  /// Loads the current state of [transaction] (proof may already have been
  /// submitted on a resumed order) and the platform QR, then shows the right
  /// step: straight to "under review" if proof already exists, otherwise the
  /// QR + upload form.
  Future<void> _loadQrAndAwaitProof(PaymentTransactionModel transaction) async {
    final txnResult = await _manualService.fetchTransaction(transaction.id);
    if (isClosed) return;
    final latest = txnResult.dataOrNull ?? transaction;

    // Resuming an order whose proof is already in — the sheet reads
    // `transaction.paymentProofUrl` to show "under review" instead of the
    // form; no need to fetch the QR again. Status stays `awaitingProof` (not
    // `submitted`, which is reserved for a fresh submission in *this*
    // session) so the outer listener's single "open the sheet" branch covers
    // both cases without risking a duplicate sheet.
    if (latest.isAwaitingReview) {
      safeEmit(
        ManualCheckoutState(
          status: ManualCheckoutStatus.awaitingProof,
          transaction: latest,
        ),
      );
      return;
    }

    final qrResult = await _manualService.fetchPaymentQr();
    if (isClosed) return;
    qrResult.when(
      success: (qr) => safeEmit(
        ManualCheckoutState(
          status: ManualCheckoutStatus.awaitingProof,
          transaction: latest,
          qr: qr,
        ),
      ),
      failure: (failure) => safeEmit(
        ManualCheckoutState(
          status: ManualCheckoutStatus.failure,
          transaction: latest,
          failure: failure,
        ),
      ),
    );
  }

  /// Re-opens the QR + upload step for an order the course already names
  /// (`pendingPayment.transactionId` with `awaiting_proof`) — no new intent,
  /// so there's no 409 to recover from.
  Future<void> resumeProof(int transactionId) async {
    if (state.isBusy) return;
    safeEmit(
      const ManualCheckoutState(status: ManualCheckoutStatus.processing),
    );
    final result = await _manualService.fetchTransaction(transactionId);
    if (isClosed) return;
    switch (result) {
      case Success(:final data):
        await _loadQrAndAwaitProof(data);
      case ResultFailure(:final failure):
        safeEmit(
          ManualCheckoutState(
            status: ManualCheckoutStatus.failure,
            failure: failure,
          ),
        );
    }
  }

  /// Uploads the payment screenshot + phone number for the current order.
  /// Stays on [ManualCheckoutStatus.awaitingProof] on failure so the sheet can
  /// show the error and let the student retry without losing the QR.
  Future<void> submitProof({
    required File file,
    required String phoneNumber,
  }) async {
    final transactionId = state.transaction?.id;
    if (transactionId == null || state.isBusy) return;
    safeEmit(state.copyWith(status: ManualCheckoutStatus.submittingProof));

    final result = await _manualService.submitPaymentProof(
      transactionId: transactionId,
      file: file,
      phoneNumber: phoneNumber,
    );
    if (isClosed) return;
    result.when(
      success: (transaction) => safeEmit(
        state.copyWith(
          status: ManualCheckoutStatus.submitted,
          transaction: transaction,
        ),
      ),
      failure: (failure) => safeEmit(
        state.copyWith(
          status: ManualCheckoutStatus.awaitingProof,
          failure: failure,
          message: failure.displayMessage,
        ),
      ),
    );
  }

  /// Clears any terminal state (submitted/failure) once the caller has
  /// reacted to it, so re-opening the flow later starts clean.
  void reset() => safeEmit(const ManualCheckoutState());
}
