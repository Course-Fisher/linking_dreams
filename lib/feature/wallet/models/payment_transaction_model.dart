/// The order ("an order was placed for X, for amount Y") behind a paid
/// enrollment — provider-agnostic, one per purchase. Its [id] is what
/// `POST /payments/:provider/initiate` needs to retry a failed attempt.
class PaymentTransactionModel {
  const PaymentTransactionModel({
    required this.id,
    required this.status,
    this.courseId,
    this.courseTitle,
    this.amount,
    this.originalAmount,
    this.discountAmount,
    this.createdAt,
    this.reviewedAt,
    this.paymentProofUrl,
    this.contactPhone,
    this.billImage,
    this.invoiceImage,
    this.remarks,
    this.adminRemarks,
    this.paymentState,
    this.invoiceAvailable = false,
    this.refundStatus,
    this.canRequestRefund,
  });

  final int id;

  /// `pending` until a payment attempt completes, then `completed`/`failed`.
  final String status;
  final int? courseId;

  /// The course's name, embedded as `course: { title }` on the order row —
  /// lets the list/detail screens name the order without a second fetch.
  final String? courseTitle;

  /// Amounts are decimal strings in the API (e.g. `"1125.00"`).
  final String? amount;
  final String? originalAmount;
  final String? discountAmount;
  final DateTime? createdAt;

  /// When staff last reviewed this order (approved/rejected a manual proof,
  /// or the moment an automatic payment settled).
  final DateTime? reviewedAt;

  /// Manual (QR) checkout only — set once `POST /transactions/:id/payment-proof`
  /// has been called. A **signed, time-limited** URL: re-fetch the transaction
  /// rather than caching it.
  final String? paymentProofUrl;

  /// The phone number the student used when submitting the payment proof.
  /// Manual (QR) checkout only. Signed/time-limited — re-fetch on each view.
  final String? contactPhone;

  /// The student's uploaded payment screenshot (same as [paymentProofUrl] —
  /// exposed here for symmetry with the admin-facing `invoiceImage`).
  /// Signed and time-limited — re-fetch on each view.
  final String? billImage;

  /// The invoice image attached by staff once the payment is approved.
  /// Signed and time-limited — re-fetch on each view.
  final String? invoiceImage;

  /// A general note on the order (distinct from [adminRemarks] — the API
  /// returns both as separate fields).
  final String? remarks;

  /// Manual (QR) checkout only — the admin's reason when [status] is `failed`
  /// (rejected). Not terminal: a fresh `intent` call starts a new attempt.
  final String? adminRemarks;

  /// Where the payment itself stands: `awaiting_proof`, `in_review`,
  /// `approved`, `rejected` or `refunded`. Finer than [status], which folds a
  /// rejected proof into `failed` — prefer this for anything the student reads.
  final String? paymentState;

  /// The payment is approved and worth more than nothing, so
  /// `GET /transactions/:id/invoice` will return a PDF (it answers `400`
  /// otherwise).
  final bool invoiceAvailable;

  /// The latest refund request's status (`pending` / `approved` / `rejected`),
  /// or null when none was filed. **List rows only** — `GET /transactions/:id`
  /// doesn't send it.
  final String? refundStatus;

  /// Whether a refund can be requested right now — true again after a
  /// rejected request. **List rows only**; null when the payload didn't say.
  final bool? canRequestRefund;

  /// An admin turned the payment proof down.
  bool get isRejected => paymentState == 'rejected';

  /// An order with no proof uploaded against it yet.
  bool get isAwaitingProof => paymentState == 'awaiting_proof';

  bool get isPending => status == 'pending';
  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';

  /// Set once an approved refund has been paid back out — a terminal state,
  /// and the only order status the app never puts there itself.
  bool get isRefunded => status == 'refunded';

  /// Manual (QR) checkout only — proof was submitted and is awaiting admin
  /// review (still `pending`, but no longer just "waiting for the student").
  bool get isAwaitingReview => paymentState == null
      ? isPending && paymentProofUrl != null
      : paymentState == 'in_review';

  /// Folds the list-only fields of [row] (the same order, as `GET
  /// /transactions` returned it) into this detail payload.
  PaymentTransactionModel withListFields(PaymentTransactionModel row) =>
      PaymentTransactionModel(
        id: id,
        status: status,
        courseId: courseId,
        courseTitle: courseTitle,
        amount: amount,
        originalAmount: originalAmount,
        discountAmount: discountAmount,
        createdAt: createdAt,
        reviewedAt: reviewedAt,
        paymentProofUrl: paymentProofUrl,
        contactPhone: contactPhone,
        billImage: billImage,
        invoiceImage: invoiceImage,
        remarks: remarks,
        adminRemarks: adminRemarks,
        paymentState: paymentState ?? row.paymentState,
        invoiceAvailable: invoiceAvailable || row.invoiceAvailable,
        refundStatus: row.refundStatus ?? refundStatus,
        canRequestRefund: row.canRequestRefund ?? canRequestRefund,
      );

  static int? _parseInt(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  factory PaymentTransactionModel.fromJson(Map<String, dynamic> json) {
    final course = json['course'];
    final rawCourseId =
        json['courseId'] ??
        json['course_id'] ??
        (course is Map ? course['id'] : null);
    final rawCourseTitle =
        json['courseTitle'] ??
        json['course_title'] ??
        (course is Map ? course['title'] : null);

    return PaymentTransactionModel(
      id: _parseInt(json['id']) ?? 0,
      status: (json['status'] as String?) ?? 'pending',
      courseId: _parseInt(rawCourseId),
      courseTitle: (rawCourseTitle as Object?)?.toString(),
      amount: json['amount']?.toString(),
      originalAmount: (json['originalAmount'] ?? json['original_amount'])
          ?.toString(),
      discountAmount: (json['discountAmount'] ?? json['discount_amount'])
          ?.toString(),
      createdAt: DateTime.tryParse(
        (json['createdAt'] ?? json['created_at'])?.toString() ?? '',
      ),
      reviewedAt: DateTime.tryParse(
        (json['reviewedAt'] ?? json['reviewed_at'])?.toString() ?? '',
      ),
      paymentProofUrl: (json['paymentProofUrl'] ?? json['payment_proof_url'])
          ?.toString(),
      contactPhone:
          (json['contactPhone'] ??
                  json['contact_phone'] ??
                  json['phoneNumber'] ??
                  json['phone_number'])
              ?.toString(),
      billImage: (json['billImage'] ?? json['bill_image'])?.toString(),
      invoiceImage: (json['invoiceImage'] ?? json['invoice_image'])?.toString(),
      remarks: json['remarks']?.toString(),
      adminRemarks:
          (json['adminRemarks'] ??
                  json['admin_remarks'] ??
                  json['cancellationReason'] ??
                  json['cancellation_reason'])
              ?.toString(),
      paymentState: (json['paymentState'] ?? json['payment_state'])
          ?.toString()
          .trim()
          .toLowerCase(),
      invoiceAvailable:
          (json['invoiceAvailable'] ?? json['invoice_available']) == true,
      refundStatus: (json['refundStatus'] ?? json['refund_status'])
          ?.toString()
          .trim()
          .toLowerCase(),
      canRequestRefund:
          (json['canRequestRefund'] ?? json['can_request_refund']) as bool?,
    );
  }
}
