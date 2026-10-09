import 'dart:typed_data';

// The resolution half of "a `transaction_completed` notification names the
// course, not the order": the screen is handed a *candidate* id and has to end
// up on the right payment — or on a clean error — without ever showing an
// unrelated order.
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/wallet/index.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePaymentService implements PaymentService {
  @override
  Future<Result<Uint8List>> downloadInvoice(int id) async =>
      const Result.failure(Failure.unknown('not in this fake'));

  _FakePaymentService({this.byId = const {}, this.mine = const []});

  /// What `GET /transactions/:id` returns; a miss 404s.
  final Map<int, PaymentTransactionModel> byId;

  /// Every order the signed-in user has — i.e. what the server filters over.
  final List<PaymentTransactionModel> mine;

  int fetchByIdCalls = 0;
  int listCalls = 0;

  /// Mirrors `PaymentServiceImpl.fetchTransactionForCourse`: one server-filtered
  /// call that also does the picking, so the cubit is handed at most one order
  /// and never ranks anything itself. Ranked the way the real one ranks — a
  /// settled order beats an in-flight one, newest first within that.
  @override
  Future<Result<PaymentTransactionModel>> fetchTransactionForCourse(
    int courseId,
  ) async {
    listCalls++;
    final matches = mine.where((t) => t.courseId == courseId).toList()
      ..sort((a, b) {
        final byStatus = _rank(b).compareTo(_rank(a));
        if (byStatus != 0) return byStatus;
        final aAt = a.createdAt, bAt = b.createdAt;
        if (aAt != null && bAt != null) return bAt.compareTo(aAt);
        return b.id.compareTo(a.id);
      });
    return matches.isEmpty
        ? const Result.failure(
            Failure.notFound('No transaction found for this course.'),
          )
        : Result.success(matches.first);
  }

  static int _rank(PaymentTransactionModel t) =>
      t.isCompleted ? 2 : (t.isFailed ? 1 : 0);

  @override
  Future<Result<PaymentTransactionModel>> fetchTransaction(int id) async {
    fetchByIdCalls++;
    final transaction = byId[id];
    return transaction == null
        ? const Result.failure(Failure.notFound())
        : Result.success(transaction);
  }

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchMyTransactions({
    String? status,
  }) async {
    listCalls++;
    return Result.success(mine);
  }

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchPendingTransactions() =>
      fetchMyTransactions(status: 'pending');

  @override
  Future<Result<EnrollmentIntentResult>> createEnrollmentIntent({
    required int courseId,
    String mode = 'full',
    List<int>? sectionIds,
    List<int>? bundleIds,
    String? couponCode,
    String provider = 'esewa_sdk',
  }) => throw UnimplementedError();

  @override
  Future<Result<EsewaSdkPayment>> initiatePayment({
    required int transactionId,
    String provider = 'esewa_sdk',
  }) => throw UnimplementedError();

  @override
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa_sdk',
  }) => throw UnimplementedError();
}

/// The refund lookup that runs once an order resolves. These tests are about
/// *which order* the cubit lands on, so this one answers "no request filed"
/// for everything and counts the calls, proving the lookup only fires for
/// orders that could actually be refunded.
class _FakeRefundService implements RefundService {
  int lookups = 0;

  @override
  Future<Result<RefundModel?>> fetchRefundForTransaction(
    int transactionId,
  ) async {
    lookups++;
    return const Result.success(null);
  }

  @override
  Future<Result<RefundModel>> requestRefund({
    required int transactionId,
    required String reason,
  }) => throw UnimplementedError();

  @override
  Future<Result<List<RefundModel>>> fetchMyRefunds({
    String? status,
    int limit = 100,
  }) => throw UnimplementedError();

  @override
  Future<Result<RefundModel>> fetchRefund(int id) => throw UnimplementedError();
}

PaymentTransactionModel _order(
  int id, {
  int? courseId,
  String status = 'completed',
  DateTime? createdAt,
}) => PaymentTransactionModel(
  id: id,
  status: status,
  courseId: courseId,
  createdAt: createdAt,
);

void main() {
  test(
    'a candidate id that belongs to the named course is used as-is',
    () async {
      final service = _FakePaymentService(
        byId: {55: _order(55, courseId: 12)},
        mine: [_order(99, courseId: 12)],
      );
      final cubit = TransactionDetailCubit(service, _FakeRefundService());

      await cubit.load(transactionId: 55, courseId: 12);

      expect(cubit.state.status, TransactionDetailStatus.success);
      expect(cubit.state.transaction?.id, 55);
      // No recovery lookup — the candidate checked out. The one list call is
      // the follow-up for `canRequestRefund`/`refundStatus`, which only
      // `GET /transactions` carries.
      expect(service.listCalls, 1);
    },
  );

  test('a candidate id belonging to another course is discarded', () async {
    // The failure mode this exists to prevent: `relatedId` was the course id
    // all along, and order #72 happens to exist for someone else's course.
    final service = _FakePaymentService(
      byId: {72: _order(72, courseId: 4)},
      mine: [_order(88, courseId: 72, status: 'completed')],
    );
    final cubit = TransactionDetailCubit(service, _FakeRefundService());

    await cubit.load(transactionId: 72, courseId: 72);

    expect(cubit.state.status, TransactionDetailStatus.success);
    expect(cubit.state.transaction?.id, 88);
    expect(cubit.state.transaction?.courseId, 72);
  });

  test('a 404 on the candidate falls back to the course lookup', () async {
    final service = _FakePaymentService(mine: [_order(88, courseId: 72)]);
    final cubit = TransactionDetailCubit(service, _FakeRefundService());

    await cubit.load(transactionId: 999, courseId: 72);

    expect(cubit.state.transaction?.id, 88);
    expect(service.fetchByIdCalls, 1);
    // The recovery lookup, plus the refund-fields follow-up.
    expect(service.listCalls, 2);
  });

  test(
    'by course alone, the settled payment wins over a newer pending one',
    () async {
      final service = _FakePaymentService(
        mine: [
          _order(
            10,
            courseId: 72,
            status: 'pending',
            createdAt: DateTime(2026, 8, 16),
          ),
          _order(
            11,
            courseId: 72,
            status: 'completed',
            createdAt: DateTime(2026, 8, 15),
          ),
          _order(
            12,
            courseId: 5,
            status: 'completed',
            createdAt: DateTime(2026, 8, 16),
          ),
        ],
      );
      final cubit = TransactionDetailCubit(service, _FakeRefundService());

      await cubit.load(courseId: 72);

      // #11: the completed one, and never #12 — a different course.
      expect(cubit.state.transaction?.id, 11);
      // Nothing to verify, so the by-id endpoint is never touched.
      expect(service.fetchByIdCalls, 0);
    },
  );

  test('two completed orders resolve to the most recent', () async {
    final service = _FakePaymentService(
      mine: [
        _order(20, courseId: 72, createdAt: DateTime(2026, 1, 1)),
        _order(21, courseId: 72, createdAt: DateTime(2026, 8, 1)),
      ],
    );
    final cubit = TransactionDetailCubit(service, _FakeRefundService());

    await cubit.load(courseId: 72);

    expect(cubit.state.transaction?.id, 21);
  });

  test('no order for the course fails cleanly, keeping the course', () async {
    final service = _FakePaymentService(mine: [_order(30, courseId: 5)]);
    final cubit = TransactionDetailCubit(service, _FakeRefundService());

    await cubit.load(transactionId: 72, courseId: 72);

    expect(cubit.state.status, TransactionDetailStatus.failure);
    expect(cubit.state.failure, isNotNull);
    // Kept so the error screen can still offer "View course".
    expect(cubit.state.courseId, 72);
  });

  test(
    'an id with no course hint is trusted, since nothing can check it',
    () async {
      // `transaction_initiated` / refunds: the target *is* the order.
      final service = _FakePaymentService(byId: {55: _order(55, courseId: 12)});
      final cubit = TransactionDetailCubit(service, _FakeRefundService());

      await cubit.load(transactionId: 55);

      expect(cubit.state.transaction?.id, 55);
      // Only the refund-fields follow-up — no recovery lookup.
      expect(service.listCalls, 1);
    },
  );

  test('refresh repeats how the screen was addressed, not what it resolved '
      'to', () async {
    final service = _FakePaymentService(
      byId: {88: _order(88, courseId: 72)},
      mine: [_order(88, courseId: 72)],
    );
    final cubit = TransactionDetailCubit(service, _FakeRefundService());

    await cubit.load(courseId: 72);
    expect(cubit.state.transactionId, 88);

    await cubit.refresh();

    expect(cubit.state.transaction?.id, 88);
    // Addressed by course, so the refresh re-runs the course lookup rather than
    // switching to a by-id fetch the caller never asked for: #88 was this
    // cubit's own conclusion, and a refresh is entitled to reach a new one.
    // Two loads × (course lookup + refund-fields follow-up).
    expect(service.listCalls, 4);
    expect(service.fetchByIdCalls, 0);
  });
}
