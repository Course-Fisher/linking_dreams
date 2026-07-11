/// The order ("an order was placed for X, for amount Y") behind a paid
/// enrollment — provider-agnostic, one per purchase. Its [id] is what
/// `POST /payments/:provider/initiate` needs to retry a failed attempt.
class PaymentTransactionModel {
  const PaymentTransactionModel({
    required this.id,
    required this.status,
    this.courseId,
    this.amount,
    this.originalAmount,
    this.discountAmount,
    this.createdAt,
  });

  final int id;

  /// `pending` until a payment attempt completes, then `completed`/`failed`.
  final String status;
  final int? courseId;

  /// Amounts are decimal strings in the API (e.g. `"1125.00"`).
  final String? amount;
  final String? originalAmount;
  final String? discountAmount;
  final DateTime? createdAt;

  factory PaymentTransactionModel.fromJson(Map<String, dynamic> json) {
    return PaymentTransactionModel(
      id: json['id'] as int? ?? 0,
      status: json['status'] as String? ?? 'pending',
      courseId: json['courseId'] as int?,
      amount: json['amount'] as String?,
      originalAmount: json['originalAmount'] as String?,
      discountAmount: json['discountAmount'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    );
  }
}
