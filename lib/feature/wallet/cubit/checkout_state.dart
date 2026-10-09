part of 'checkout_cubit.dart';

enum CheckoutStatus {
  idle,

  /// `intent` or `initiate` call in flight.
  processing,

  /// Free path complete — enrolled without payment.
  enrolled,

  /// The native eSewa sheet is open for [CheckoutState.payment]; awaiting the
  /// SDK's success/failure/cancel callback.
  awaitingGateway,

  /// Authoritative status poll in flight.
  verifying,

  /// `accessGranted: true` — refresh the course, it's unlocked.
  unlocked,

  /// Gateway still says `pending` (or verification couldn't complete) —
  /// offer "check again".
  paymentPending,

  /// Gateway says `failed` — offer a retry (new attempt on the same order).
  paymentFailed,

  /// `intent` came back `409` and there is **no pending order** to resume, so
  /// the conflict is the other kind: the student already holds this course.
  ///
  /// Not a [failure] — nothing went wrong and there is nothing to retry. The
  /// screen's own purchase state simply disagreed with the server's; it should
  /// re-check and settle on "Go to course" instead of showing a red error the
  /// student can do nothing about. (`docs/payment_api.md`: "If
  /// `/transactions/my?status=pending` has no match for the course, treat the
  /// `409` as 'already enrolled' and re-check `GET /enrollments/course/:id`".)
  alreadyEnrolled,

  /// An API call failed (including intent 409s — message comes from the API).
  failure,
}

class CheckoutState {
  const CheckoutState({
    this.status = CheckoutStatus.idle,
    this.payment,
    this.failure,
    this.message,
  });

  final CheckoutStatus status;

  /// The eSewa SDK config, set while [CheckoutStatus.awaitingGateway].
  final EsewaSdkPayment? payment;
  final Failure? failure;

  /// Optional user-facing note (e.g. why we parked in `paymentPending`).
  final String? message;

  /// A call is in flight (or the native sheet is launching) — ignore taps.
  bool get isBusy =>
      status == CheckoutStatus.processing ||
      status == CheckoutStatus.awaitingGateway ||
      status == CheckoutStatus.verifying;
}
