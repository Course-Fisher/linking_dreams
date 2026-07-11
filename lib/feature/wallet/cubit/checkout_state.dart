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

  /// The signed gateway form, set while [CheckoutStatus.awaitingGateway].
  final GatewayPaymentModel? payment;
  final Failure? failure;

  /// Optional user-facing note (e.g. why we parked in `paymentPending`).
  final String? message;

  /// A call is in flight (or the native sheet is launching) — ignore taps.
  bool get isBusy =>
      status == CheckoutStatus.processing ||
      status == CheckoutStatus.awaitingGateway ||
      status == CheckoutStatus.verifying;
}
