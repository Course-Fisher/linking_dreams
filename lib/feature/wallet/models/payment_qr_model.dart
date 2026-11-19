/// Response of `GET /settings/payment-qr` — the single platform-wide QR code
/// shown during manual checkout. No permission beyond being authenticated is
/// required to read it.
class PaymentQrModel {
  const PaymentQrModel({required this.paymentQrImageUrl});

  final String paymentQrImageUrl;

  factory PaymentQrModel.fromJson(Map<String, dynamic> json) {
    return PaymentQrModel(
      paymentQrImageUrl: json['paymentQrImageUrl'] as String? ?? '',
    );
  }
}
