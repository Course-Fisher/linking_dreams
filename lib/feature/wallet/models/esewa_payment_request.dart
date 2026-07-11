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

  /// Amount to charge, in NPR (whole rupees).
  final double amount;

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
    final rawAmount =
        fields['total_amount'] ?? fields['amount'] ?? '0';
    return EsewaPaymentRequest(
      productId: payment.providerRef ?? '',
      productName: productName,
      amount: double.tryParse(rawAmount.replaceAll(',', '')) ?? 0,
      callbackUrl: fields['success_url'],
    );
  }
}
