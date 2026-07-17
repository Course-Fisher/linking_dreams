import '../../learning/models/index.dart';
import 'gateway_payment_model.dart';
import 'payment_transaction_model.dart';

/// Response of `POST /enrollments/intent` — the single entry point to
/// checkout. Two shapes share it (docs/payment_api.md):
///
/// - **Free path** (wholly-free course, or `mode: "free"`): [enrollment] is
///   set, [payment] is null — access is already granted, nothing more to do.
/// - **Paid path**: [transaction] (the order) and [payment] (the signed
///   gateway form) are set — submit the form, then confirm via the status
///   endpoint.
class EnrollmentIntentResult {
  const EnrollmentIntentResult({
    required this.status,
    required this.isFree,
    this.enrollment,
    this.transaction,
    this.payment,
  });

  /// `completed` / `active` on the free path, `pending` on the paid path.
  final String status;
  final bool isFree;
  final EnrollmentModel? enrollment;
  final PaymentTransactionModel? transaction;
  final GatewayPaymentModel? payment;

  /// Branch rule from the docs: no `payment` object → enrolled, done.
  bool get requiresPayment => payment != null;

  factory EnrollmentIntentResult.fromJson(Map<String, dynamic> json) {
    return EnrollmentIntentResult(
      status: json['status'] as String? ?? '',
      isFree: json['isFree'] as bool? ?? false,
      enrollment: json['enrollment'] is Map<String, dynamic>
          ? EnrollmentModel.fromJson(json['enrollment'] as Map<String, dynamic>)
          : null,
      transaction: json['transaction'] is Map<String, dynamic>
          ? PaymentTransactionModel.fromJson(
              json['transaction'] as Map<String, dynamic>,
            )
          : null,
      payment: json['payment'] is Map<String, dynamic>
          ? GatewayPaymentModel.fromJson(
              json['payment'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}
