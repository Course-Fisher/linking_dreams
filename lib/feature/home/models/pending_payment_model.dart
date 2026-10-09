/// Where a not-yet-settled manual payment stands, as `pendingPayment` reports
/// it on the course, the enrollment and each installment bundle.
enum PendingPaymentState {
  /// An order exists but no proof has been uploaded for it yet.
  awaitingProof,

  /// Proof is in and an admin is looking at it — nothing left for the student
  /// to do but wait.
  inReview,
  unknown;

  factory PendingPaymentState.fromJson(String? value) => switch (value
      ?.trim()
      .toLowerCase()) {
    'awaiting_proof' || 'awaitingproof' => PendingPaymentState.awaitingProof,
    'in_review' || 'inreview' => PendingPaymentState.inReview,
    _ => PendingPaymentState.unknown,
  };
}

/// The student's open payment for a course (`pendingPayment`), or — on a
/// bundle row — just the order id and its state. Null on the wire when there
/// is nothing pending.
class PendingPaymentModel {
  const PendingPaymentModel({
    required this.transactionId,
    required this.state,
    this.amount,
    this.bundleIds = const [],
    this.moduleIds = const [],
  });

  /// The order to upload proof against (`POST /transactions/:id/payment-proof`).
  final int transactionId;
  final PendingPaymentState state;

  /// Decimal string (`"219.99"`). Absent on bundle rows.
  final String? amount;

  /// What the order is buying. Both empty on bundle rows, which only restate
  /// the id and state.
  final List<int> bundleIds;
  final List<int> moduleIds;

  bool get isInReview => state == PendingPaymentState.inReview;
  bool get isAwaitingProof => state == PendingPaymentState.awaitingProof;

  /// Whether this order is what would unlock [moduleId].
  bool coversModule(int moduleId) => moduleIds.contains(moduleId);

  static PendingPaymentModel? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['transactionId'];
    final transactionId = id is num ? id.toInt() : int.tryParse('$id');
    if (transactionId == null) return null;
    List<int> ids(String key) =>
        (json[key] as List<dynamic>?)
            ?.map((e) => e is num ? e.toInt() : int.tryParse('$e'))
            .whereType<int>()
            .toList() ??
        const [];
    return PendingPaymentModel(
      transactionId: transactionId,
      state: PendingPaymentState.fromJson(json['paymentState'] as String?),
      amount: json['amount']?.toString(),
      bundleIds: ids('bundleIds'),
      moduleIds: ids('moduleIds'),
    );
  }
}
