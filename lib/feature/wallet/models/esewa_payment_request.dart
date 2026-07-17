import 'gateway_payment_model.dart';

/// The details the eSewa mobile SDK needs to launch a payment sheet.
///
/// Built from the backend's signed [GatewayPaymentModel] so the SDK pays the
/// **same** transaction the server created — [productId] is the server's
/// `transaction_uuid` (the `providerRef`), which the authoritative status poll
/// looks the payment up by.
class EsewaPaymentRequest {
  const EsewaPaymentRequest({
    required this.productId,
    required this.productName,
    required this.amount,
    this.callbackUrl,
  });

  /// The server's `transaction_uuid` for this attempt — must match so the
  /// backend's status check finds the payment.
  final String productId;

  /// Shown on the eSewa sheet, e.g. the course title.
  final String productName;

  /// The backend's signed `total_amount`, passed to the SDK **verbatim** — the
  /// native SDK re-signs the payment from this value, so it must match the
  /// server's transaction exactly (e.g. `"69.99"`). Rounding or reformatting it
  /// (e.g. `69.99` → `70`) makes the backend's amount verification fail and the
  /// course never unlocks. Kept as a String so no `double` round-trip can alter it.
  final String amount;

  /// Optional gateway callback URL (unused by the native sheet flow).
  final String? callbackUrl;

  /// Builds the SDK request from a backend-signed gateway form. Reads the
  /// amount and reference straight out of the signed fields so nothing is
  /// recomputed on the client.
  factory EsewaPaymentRequest.fromGateway(
    GatewayPaymentModel payment, {
    required String productName,
  }) {
    final fields = payment.fields;
    return EsewaPaymentRequest(
      productId: payment.providerRef ?? '',
      productName: productName,
      amount: fields['total_amount'] ?? fields['amount'] ?? '0',
      callbackUrl: fields['success_url'],
    );
  }
}
