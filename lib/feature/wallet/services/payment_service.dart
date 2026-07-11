import '../../../core/index.dart';
import '../models/index.dart';

/// Client legs of the checkout flow (docs/payment_api.md). The gateway's
/// `success`/`failure` callbacks are hit by eSewa's servers, never by the app.
abstract interface class PaymentService {
  /// `POST /enrollments/intent` — always the first call. Creates the order and
  /// the first payment attempt (paid), or enrolls immediately (free).
  ///
  /// [mode] is `full` (default) or `free` (free-tier join of a paid course).
  /// Pass [sectionIds] for a section-only purchase — [mode] is omitted then.
  Future<Result<EnrollmentIntentResult>> createEnrollmentIntent({
    required int courseId,
    String mode = 'full',
    List<int>? sectionIds,
    String? couponCode,
    String provider = 'esewa',
  });

  /// `POST /payments/:provider/initiate` — retry-only: a fresh attempt (new
  /// signed form + providerRef) on an existing `pending` transaction.
  Future<Result<GatewayPaymentModel>> initiatePayment({
    required int transactionId,
    String provider = 'esewa',
  });

  /// `GET /payments/:provider/status/:providerRef` — authoritative, idempotent
  /// verification. Call after the gateway closes; trust this, not the redirect.
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa',
  });

  /// `GET /transactions/my?status=pending` — recovery lookup for an interrupted
  /// checkout. When `intent` 409s because a pending order already exists, its
  /// `transactionId` isn't in the 409 body (and no enrollment row exists yet to
  /// read it back from), so this finds that order to resume via [initiatePayment].
  Future<Result<List<PaymentTransactionModel>>> fetchPendingTransactions();
}
