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
    this.paymentProofUrl,
    this.adminRemarks,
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

  /// Manual (QR) checkout only — set once `POST /transactions/:id/payment-proof`
  /// has been called. A **signed, time-limited** URL: re-fetch the transaction
  /// rather than caching it.
  final String? paymentProofUrl;

  /// Manual (QR) checkout only — the admin's reason when [status] is `failed`
  /// (rejected). Not terminal: a fresh `intent` call starts a new attempt.
  final String? adminRemarks;

  bool get isPending => status == 'pending';
  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';

  /// Manual (QR) checkout only — proof was submitted and is awaiting admin
  /// review (still `pending`, but no longer just "waiting for the student").
  bool get isAwaitingReview => isPending && paymentProofUrl != null;

  factory PaymentTransactionModel.fromJson(Map<String, dynamic> json) {
    return PaymentTransactionModel(
      id: json['id'] as int? ?? 0,
      status: json['status'] as String? ?? 'pending',
      courseId: json['courseId'] as int?,
      amount: json['amount'] as String?,
      originalAmount: json['originalAmount'] as String?,
      discountAmount: json['discountAmount'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      paymentProofUrl: json['paymentProofUrl'] as String?,
      adminRemarks: json['adminRemarks'] as String?,
    );
  }
}
