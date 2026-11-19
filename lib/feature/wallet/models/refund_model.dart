/// Where a refund request stands. The API's own vocabulary
/// (`pending | approved | rejected`) plus a catch-all so an unknown value the
/// backend adds later renders instead of crashing the screen.
enum RefundStatus { pending, approved, rejected, unknown }

extension RefundStatusX on RefundStatus {
  /// Still with the reviewers — the only state where the student waits.
  bool get isPending => this == RefundStatus.pending;
  bool get isApproved => this == RefundStatus.approved;
  bool get isRejected => this == RefundStatus.rejected;

  /// A decision has been made either way.
  bool get isDecided => isApproved || isRejected;

  /// The word shown on the status chip.
  String get label => switch (this) {
    RefundStatus.pending => 'Under review',
    RefundStatus.approved => 'Approved',
    RefundStatus.rejected => 'Rejected',
    RefundStatus.unknown => 'Requested',
  };
}

RefundStatus _parseStatus(String? raw) => switch (raw?.trim().toLowerCase()) {
  'pending' || 'requested' || 'open' => RefundStatus.pending,
  'approved' ||
  'accepted' ||
  'refunded' ||
  'completed' => RefundStatus.approved,
  'rejected' || 'declined' || 'denied' => RefundStatus.rejected,
  _ => RefundStatus.unknown,
};

/// One refund request the student filed against a completed order
/// (`POST /refunds`, read back through `GET /refunds` / `GET /refunds/:id`).
///
/// The app **only ever requests**: approving, rejecting and actually moving the
/// money are staff actions taken outside the app, so every field past [reason]
/// is something the reviewers wrote, not something this client can set.
class RefundModel {
  const RefundModel({
    required this.id,
    required this.status,
    this.transactionId,
    this.reason,
    this.amount,
    this.adminRemarks,
    this.proofImage,
    this.createdAt,
    this.reviewedAt,
  });

  final int id;
  final RefundStatus status;

  /// The order this request is against. Nullable because some responses embed
  /// the order as `transaction: { id }` rather than a flat id, and a `POST`
  /// echo may omit it entirely.
  final int? transactionId;

  /// What the student typed when requesting. The API requires ≥ 3 characters.
  final String? reason;

  /// Amounts are decimal strings in the API (e.g. `"1125.00"`).
  final String? amount;

  /// The reviewer's note — why it was approved or rejected. Present only once
  /// a decision has been made, and only when staff wrote one.
  final String? adminRemarks;

  /// Staff's proof that the refund was paid out (a transfer screenshot).
  /// A **signed, time-limited** URL — re-fetch rather than caching it.
  final String? proofImage;

  final DateTime? createdAt;

  /// When staff ruled on the request.
  final DateTime? reviewedAt;

  bool get isPending => status.isPending;
  bool get isApproved => status.isApproved;
  bool get isRejected => status.isRejected;

  /// Whether this request still blocks filing another one for the same order.
  /// A rejected request doesn't — the student may appeal with a better reason.
  bool get isOpen => !status.isRejected;

  static int? _parseInt(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static DateTime? _parseDate(dynamic v) =>
      DateTime.tryParse(v?.toString() ?? '');

  factory RefundModel.fromJson(Map<String, dynamic> json) {
    final transaction = json['transaction'];
    final rawTransactionId =
        json['transactionId'] ??
        json['transaction_id'] ??
        (transaction is Map ? transaction['id'] : null);

    return RefundModel(
      id: _parseInt(json['id']) ?? 0,
      status: _parseStatus(json['status'] as String?),
      transactionId: _parseInt(rawTransactionId),
      reason: (json['reason'] ?? json['requestReason'])?.toString(),
      amount: (json['amount'] ?? json['refundAmount'] ?? json['refund_amount'])
          ?.toString(),
      adminRemarks:
          (json['adminRemarks'] ??
                  json['admin_remarks'] ??
                  json['remarks'] ??
                  json['decisionReason'] ??
                  json['rejectionReason'])
              ?.toString(),
      proofImage: (json['proofImage'] ?? json['proof_image'])?.toString(),
      createdAt: _parseDate(json['createdAt'] ?? json['created_at']),
      reviewedAt: _parseDate(
        json['reviewedAt'] ?? json['reviewed_at'] ?? json['decidedAt'],
      ),
    );
  }
}
