/// Response of `GET /payments/:provider/status/:providerRef` — the
/// authoritative, idempotent post-payment check. The backend re-verifies with
/// the gateway server-to-server, so [accessGranted] here (not the browser
/// redirect) is what unlocks the course.
class PaymentStatusModel {
  const PaymentStatusModel({
    required this.providerRef,
    required this.paymentStatus,
    required this.accessGranted,
    this.providerTxnId,
    this.transactionId,
    this.transactionStatus,
  });

  final String providerRef;

  /// Live gateway result: `completed` / `pending` / `failed`.
  final String paymentStatus;
  final bool accessGranted;
  final String? providerTxnId;
  final int? transactionId;
  final String? transactionStatus;

  /// Still settling on the gateway side — poll again.
  bool get isPending => !accessGranted && paymentStatus == 'pending';

  /// Cancelled/failed at the gateway — offer a retry (`initiate`).
  bool get isFailed => paymentStatus == 'failed';

  factory PaymentStatusModel.fromJson(Map<String, dynamic> json) {
    final payment = json['payment'] is Map<String, dynamic>
        ? json['payment'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final transaction = json['transaction'] is Map<String, dynamic>
        ? json['transaction'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return PaymentStatusModel(
      providerRef: json['providerRef'] as String? ?? '',
      paymentStatus: payment['status'] as String? ?? 'pending',
      accessGranted: json['accessGranted'] as bool? ?? false,
      providerTxnId: payment['providerTxnId'] as String?,
      transactionId: transaction['id'] as int?,
      transactionStatus: transaction['status'] as String?,
    );
  }
}
