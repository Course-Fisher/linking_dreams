part of 'manual_checkout_cubit.dart';

enum ManualCheckoutStatus {
  idle,

  /// `intent` (or a 409 recovery lookup + QR fetch) in flight.
  processing,

  /// Free path complete — enrolled without payment (defensive; manual is
  /// only offered for paid courses).
  enrolled,

  /// [ManualCheckoutState.qr] is ready and [ManualCheckoutState.transaction]
  /// is the order to attach the proof to — show the QR + upload form.
  awaitingProof,

  /// `POST .../payment-proof` in flight.
  submittingProof,

  /// Proof accepted. The transaction is still `pending` — an admin has to
  /// review it before the course unlocks (surfaced via the course's own
  /// `myEnrollmentStatus: payment_pending`, same as eSewa's pending path).
  submitted,

  /// `intent` came back `409` with no pending order to resume — the student
  /// already holds this course. See [EnrollmentConflict]; the eSewa path has
  /// the same state for the same reason.
  alreadyEnrolled,

  /// An API call failed.
  failure,
}

class ManualCheckoutState {
  const ManualCheckoutState({
    this.status = ManualCheckoutStatus.idle,
    this.transaction,
    this.qr,
    this.failure,
    this.message,
  });

  final ManualCheckoutStatus status;

  /// The manual order — set once [ManualCheckoutStatus.awaitingProof].
  final PaymentTransactionModel? transaction;

  /// The platform QR image, set alongside [transaction].
  final PaymentQrModel? qr;
  final Failure? failure;

  /// Optional user-facing note (e.g. why a proof submission was rejected).
  final String? message;

  /// A call is in flight — ignore taps.
  bool get isBusy =>
      status == ManualCheckoutStatus.processing ||
      status == ManualCheckoutStatus.submittingProof;

  ManualCheckoutState copyWith({
    ManualCheckoutStatus? status,
    PaymentTransactionModel? transaction,
    PaymentQrModel? qr,
    Failure? failure,
    String? message,
  }) {
    return ManualCheckoutState(
      status: status ?? this.status,
      transaction: transaction ?? this.transaction,
      qr: qr ?? this.qr,
      failure: failure,
      message: message,
    );
  }
}
