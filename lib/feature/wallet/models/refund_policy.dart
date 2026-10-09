import 'payment_transaction_model.dart';
import 'refund_model.dart';

/// Why an order can't be refunded right now — one reason per rule in
/// [RefundPolicy.criteria], in the order they're checked.
enum RefundBlocker {
  /// The money never went through, so there's nothing to send back.
  notPaid,

  /// A free enrolment (Rs. 0) — same idea, no amount to return.
  nothingPaid,

  /// Past [RefundPolicy.windowDays] from the payment date.
  windowClosed,

  /// A request is already filed and waiting on (or settled by) a reviewer.
  alreadyRequested,

  /// The server says no (`canRequestRefund: false`) for a reason this client
  /// can't name from what it holds.
  notAllowed,
}

/// The verdict for one order: whether "Request a refund" is offered, and the
/// sentence explaining it when it isn't.
class RefundEligibility {
  const RefundEligibility._(this.blocker, {this.daysLeft});

  const RefundEligibility.eligible({int? daysLeft})
    : this._(null, daysLeft: daysLeft);

  const RefundEligibility.blocked(RefundBlocker blocker) : this._(blocker);

  /// Null when the order qualifies.
  final RefundBlocker? blocker;

  /// Whole days left in the refund window, when one applies. Null when the
  /// order's payment date is unknown (the server is the judge then).
  final int? daysLeft;

  bool get isEligible => blocker == null;

  /// The last day of the window, worth calling out before it lapses.
  bool get isClosingSoon => isEligible && daysLeft != null && daysLeft! <= 1;

  /// Why the request can't be made, phrased for the student. Null when it can.
  String? get message => switch (blocker) {
    null => null,
    RefundBlocker.notPaid =>
      'Only completed payments can be refunded. This order hasn\'t been paid.',
    RefundBlocker.nothingPaid =>
      'There\'s nothing to refund — this enrolment was free.',
    RefundBlocker.windowClosed =>
      'The ${RefundPolicy.windowDays}-day refund window for this payment has '
          'closed. Contact support if you think this is a mistake.',
    RefundBlocker.alreadyRequested =>
      'You\'ve already requested a refund for this order.',
    RefundBlocker.notAllowed =>
      'A refund can\'t be requested for this order right now. Contact '
          'support if you think this is a mistake.',
  };
}

/// The refund rules, in one place, checked the same way everywhere.
///
/// These mirror what the reviewers apply — the server has the final say, so a
/// request that slips past this check is refused there rather than here. What
/// this class buys is an honest screen: the student sees the rules and whether
/// they're met *before* typing a reason.
abstract final class RefundPolicy {
  const RefundPolicy._();

  /// Days from the payment date in which a refund may be requested.
  static const int windowDays = 7;

  /// The API's own floor for `reason` (`minLength: 3`). Enforced here so a
  /// too-short reason is caught before the round trip, not after it.
  static const int minReasonLength = 3;

  /// Guards the text field against a wall of text no reviewer will read.
  static const int maxReasonLength = 500;

  /// The rules, worded for the student — shown as a checklist on the request
  /// card and again inside the sheet. Order matches [RefundBlocker].
  static const List<String> criteria = [
    'The payment for this order is completed',
    'It\'s been $windowDays days or less since you paid',
    'You haven\'t already requested a refund for this order',
  ];

  /// What happens after the request — the part that isn't a rule but is the
  /// thing students most need told, since nothing is automatic.
  static const String reviewNote =
      'Refunds aren\'t automatic. Our team reviews every request and will '
      'contact you on your registered phone or email. If it\'s approved, the '
      'amount goes back to the account you paid from.';

  /// Whether [transaction] can be refunded right now, given the [existing]
  /// request against it (null when there is none).
  ///
  /// [now] is injectable so the window check is testable without a clock.
  static RefundEligibility evaluate({
    required PaymentTransactionModel transaction,
    RefundModel? existing,
    DateTime? now,
  }) {
    // `canRequestRefund` is the backend's own answer — it knows the real
    // window, and that a rejected request may be filed again. The local rules
    // below stand in when the payload didn't carry it, and name the reason
    // when the answer is no.
    final allowed = transaction.canRequestRefund;
    if (allowed == true) return const RefundEligibility.eligible();

    if (!transaction.isCompleted) {
      return const RefundEligibility.blocked(RefundBlocker.notPaid);
    }

    final paid = double.tryParse(transaction.amount ?? '');
    if (paid != null && paid <= 0) {
      return const RefundEligibility.blocked(RefundBlocker.nothingPaid);
    }

    // A rejected request doesn't lock the order — the student can come back
    // with a fuller explanation. A pending or approved one does.
    if (existing != null && existing.isOpen) {
      return const RefundEligibility.blocked(RefundBlocker.alreadyRequested);
    }

    // No payment date means no way to age the order here; let the server rule.
    final paidAt = transaction.createdAt;
    if (paidAt == null) {
      return allowed == false
          ? const RefundEligibility.blocked(RefundBlocker.notAllowed)
          : const RefundEligibility.eligible();
    }

    final elapsed = (now ?? DateTime.now()).difference(paidAt).inDays;
    if (elapsed >= windowDays) {
      return const RefundEligibility.blocked(RefundBlocker.windowClosed);
    }
    if (allowed == false) {
      return const RefundEligibility.blocked(RefundBlocker.notAllowed);
    }
    return RefundEligibility.eligible(daysLeft: windowDays - elapsed);
  }

  /// Validation for the reason field, matching what the API will accept.
  /// Returns null when [reason] is fine.
  static String? validateReason(String reason) {
    final trimmed = reason.trim();
    if (trimmed.length < minReasonLength) {
      return 'Tell us why in at least $minReasonLength characters.';
    }
    if (trimmed.length > maxReasonLength) {
      return 'Please keep this under $maxReasonLength characters.';
    }
    return null;
  }
}
