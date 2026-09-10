// The refund rules, checked without a network or a clock. These decide what
// the payment screen offers, so getting them wrong either hides a refund the
// student is entitled to or invites a request the server will refuse.
import 'package:course_fisher/feature/wallet/index.dart';
import 'package:flutter_test/flutter_test.dart';

PaymentTransactionModel _order({
  String status = 'completed',
  String? amount = '1125.00',
  DateTime? paidAt,
}) => PaymentTransactionModel(
  id: 1,
  status: status,
  amount: amount,
  createdAt: paidAt,
);

RefundModel _refund(String status) =>
    RefundModel(id: 9, status: _statusOf(status), transactionId: 1);

RefundStatus _statusOf(String raw) =>
    RefundModel.fromJson({'id': 0, 'status': raw}).status;

void main() {
  // Fixed so the window arithmetic doesn't drift with the day the suite runs.
  final now = DateTime(2026, 9, 7, 12);

  group('RefundPolicy.evaluate', () {
    test('a fresh, paid order qualifies and counts down the window', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(paidAt: now.subtract(const Duration(days: 2))),
        now: now,
      );

      expect(result.isEligible, isTrue);
      expect(result.daysLeft, RefundPolicy.windowDays - 2);
      expect(result.isClosingSoon, isFalse);
    });

    test('the last day of the window is flagged as closing', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(
          paidAt: now.subtract(Duration(days: RefundPolicy.windowDays - 1)),
        ),
        now: now,
      );

      expect(result.isEligible, isTrue);
      expect(result.daysLeft, 1);
      expect(result.isClosingSoon, isTrue);
    });

    test('a payment older than the window is closed out', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(
          paidAt: now.subtract(Duration(days: RefundPolicy.windowDays)),
        ),
        now: now,
      );

      expect(result.isEligible, isFalse);
      expect(result.blocker, RefundBlocker.windowClosed);
      expect(result.message, contains('refund window'));
    });

    test('an unpaid order has nothing to send back', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(status: 'pending', paidAt: now),
        now: now,
      );

      expect(result.blocker, RefundBlocker.notPaid);
    });

    test('a free enrolment has nothing to send back either', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(amount: '0', paidAt: now),
        now: now,
      );

      expect(result.blocker, RefundBlocker.nothingPaid);
    });

    test('a pending request blocks a second one', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(paidAt: now),
        existing: _refund('pending'),
        now: now,
      );

      expect(result.blocker, RefundBlocker.alreadyRequested);
    });

    test('an approved request blocks one too', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(paidAt: now),
        existing: _refund('approved'),
        now: now,
      );

      expect(result.blocker, RefundBlocker.alreadyRequested);
    });

    test('a rejected request does not — the student may come back', () {
      final result = RefundPolicy.evaluate(
        transaction: _order(paidAt: now),
        existing: _refund('rejected'),
        now: now,
      );

      expect(result.isEligible, isTrue);
    });

    test('no payment date leaves the ruling to the server', () {
      final result = RefundPolicy.evaluate(transaction: _order(), now: now);

      expect(result.isEligible, isTrue);
      expect(result.daysLeft, isNull);
      expect(result.isClosingSoon, isFalse);
    });
  });

  group('RefundPolicy.validateReason', () {
    test('accepts a reason at the API\'s own floor', () {
      expect(RefundPolicy.validateReason('   yes   '), isNull);
    });

    test('rejects one below it', () {
      expect(RefundPolicy.validateReason('no'), isNotNull);
    });

    test('rejects a wall of text', () {
      expect(
        RefundPolicy.validateReason('x' * (RefundPolicy.maxReasonLength + 1)),
        isNotNull,
      );
    });
  });

  group('RefundModel.fromJson', () {
    test('reads the order out of an embedded transaction object', () {
      final refund = RefundModel.fromJson({
        'id': 12,
        'status': 'approved',
        'transaction': {'id': 88},
        'reason': 'Enrolled by mistake',
      });

      expect(refund.transactionId, 88);
      expect(refund.status, RefundStatus.approved);
      expect(refund.isOpen, isTrue);
    });

    test('a status this build has never seen still renders', () {
      final refund = RefundModel.fromJson({'id': 1, 'status': 'escalated'});

      expect(refund.status, RefundStatus.unknown);
      expect(refund.status.label, 'Requested');
      // Unknown is treated as still open — safer than inviting a duplicate.
      expect(refund.isOpen, isTrue);
    });
  });
}
