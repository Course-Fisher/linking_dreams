import '../../../core/index.dart';
import '../models/index.dart';

/// Client legs of the eSewa **Mobile SDK** checkout (docs/payment_mobile.md).
///
/// The single most important rule: mobile pays through the SDK, so `provider`
/// is **always `esewa_sdk`** — never the web default `esewa`. Mixing them makes
/// the backend verify against the wrong eSewa product and fail a real payment.
abstract interface class PaymentService {
  /// `POST /enrollments/intent` — always the first call. Creates the order and
  /// the first payment attempt (paid), or enrolls immediately (free).
  ///
  /// [mode] is `full` (default) or `free` (free-tier join of a paid course).
  /// Pass [sectionIds] for a section-only purchase — [mode] is omitted then.
  /// Pass [bundleIds] for installment bundle purchase.
  Future<Result<EnrollmentIntentResult>> createEnrollmentIntent({
    required int courseId,
    String mode = 'full',
    List<int>? sectionIds,
    List<int>? bundleIds,
    String? couponCode,
    String provider = 'esewa_sdk',
  });

  /// `POST /payments/esewa_sdk/initiate` — opens a **new** payment attempt on an
  /// existing (still-`pending`) order. Retries only: `intent` creates the order,
  /// this reuses it. Returns a fresh SDK config with a new `productId`.
  Future<Result<EsewaSdkPayment>> initiatePayment({
    required int transactionId,
    String provider = 'esewa_sdk',
  });

  /// `GET /payments/esewa_sdk/status/:providerRef` — authoritative, idempotent
  /// verification. Call after the SDK returns (from *all* callbacks); trust
  /// this, not the SDK's own success/failure signal.
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa_sdk',
  });

  /// `GET /transactions/my?status=pending` — recovery lookup for an interrupted
  /// checkout. When `intent` 409s because a pending order already exists, its
  /// `transactionId` isn't in the 409 body, so this finds that order — then
  /// checkout resumes on it via [initiatePayment].
  Future<Result<List<PaymentTransactionModel>>> fetchPendingTransactions();

  /// `GET /transactions/my` — the caller's orders, newest first, optionally
  /// narrowed to one [status].
  ///
  /// The second recovery lookup: a `transaction_completed` notification names
  /// the *course*, not the order, so the transaction screen finds the order
  /// here. Filtering by course is done client-side — `/transactions/my` is only
  /// specified to take `status`.
  Future<Result<List<PaymentTransactionModel>>> fetchMyTransactions({
    String? status,
  });

  /// `GET /transactions/course-:courseId` — order for a given course.
  Future<Result<PaymentTransactionModel>> fetchTransactionForCourse(
    int courseId,
  );

  /// `GET /transactions/:id` — one order, by id. 404s if it isn't the caller's.
  ///
  /// This is what a `transaction`-targeted notification opens
  /// (`transaction_initiated`, `refund_approved`, `refund_rejected`) — the id
  /// arrives as `target.id` on the notification row.
  Future<Result<PaymentTransactionModel>> fetchTransaction(int id);
}
