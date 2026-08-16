import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'transaction_detail_state.dart';

/// Drives the transaction detail screen — the landing place for every
/// payment-related notification (`transaction_initiated`, `refund_approved`,
/// `refund_rejected`, and `transaction_completed`).
///
/// Read-only: `GET /transactions/:id`, no mutation. Registered as a factory so
/// each opened screen fetches fresh — the row's status is exactly what the
/// notification is about, so a cached copy would defeat the point.
class TransactionDetailCubit extends AppCubit<TransactionDetailState> {
  TransactionDetailCubit(this._service) : super(const TransactionDetailState());

  final PaymentService _service;

  /// Log tag shared with the notification resolver, so one grep for `NOTIFY`
  /// follows a tap from the row all the way to the order it landed on.
  static const String _tag = 'NOTIFY';

  /// Opens one order. Give it [transactionId], [courseId], or both.
  ///
  /// [transactionId] is treated as a **candidate**, not a certainty: a
  /// `transaction_completed` notification names the course (its `target` is the
  /// course; only its `relatedId` might be the order), so the id can be missing
  /// or belong to something else entirely. [courseId] is what makes that safe —
  /// a fetched order is accepted only when it belongs to that course, and
  /// otherwise the course's own most recent order is looked up. See
  /// `NotificationDeepLink`.
  Future<void> load({int? transactionId, int? courseId}) async {
    assert(
      transactionId != null || courseId != null,
      'load needs an order id, a course id, or both',
    );
    emit(
      TransactionDetailState(
        status: TransactionDetailStatus.loading,
        transactionId: transactionId,
        courseId: courseId,
      ),
    );

    Failure? failure;

    if (transactionId != null) {
      final result = await _service.fetchTransaction(transactionId);
      if (isClosed) return;
      final transaction = result.dataOrNull;
      if (transaction != null && _matchesCourse(transaction, courseId)) {
        _emitTransaction(transaction, courseId: courseId);
        return;
      }
      failure = result.when(success: (_) => null, failure: (f) => f);
      AppLogger.i(
        '  order #$transactionId did not resolve '
        '(${transaction == null ? failure?.displayMessage ?? 'not found' : 'belongs to course ${transaction.courseId}, not $courseId'})'
        '${courseId == null ? '' : ' — looking up course $courseId\'s own order'}',
        name: _tag,
      );
    }

    // Nothing left to try: either the id was all we had, or it was wrong and no
    // course was named to recover from.
    if (courseId == null) {
      safeEmit(
        state.copyWith(
          status: TransactionDetailStatus.failure,
          failure: failure ?? const Failure.notFound('Payment not found.'),
        ),
      );
      return;
    }

    final recovered = await _service.fetchMyTransactions();
    if (isClosed) return;
    final match = recovered.when(
      success: (transactions) => _pickForCourse(transactions, courseId),
      failure: (f) {
        failure ??= f;
        return null;
      },
    );
    if (match == null) {
      AppLogger.e(
        '  no order found for course $courseId — showing the error state',
        name: _tag,
      );
      safeEmit(
        state.copyWith(
          status: TransactionDetailStatus.failure,
          failure:
              failure ??
              const Failure.notFound(
                'No payment found for this course. It may have been removed.',
              ),
        ),
      );
      return;
    }
    AppLogger.i('  resolved to order #${match.id}', name: _tag);
    _emitTransaction(match, courseId: courseId);
  }

  Future<void> refresh() async {
    final id = state.transactionId;
    final courseId = state.courseId;
    if (id == null && courseId == null) return;
    await load(transactionId: id, courseId: courseId);
  }

  void _emitTransaction(PaymentTransactionModel transaction, {int? courseId}) {
    safeEmit(
      TransactionDetailState(
        status: TransactionDetailStatus.success,
        // The *resolved* id, so a later refresh re-fetches this exact order
        // rather than repeating the lookup.
        transactionId: transaction.id,
        courseId: transaction.courseId ?? courseId,
        transaction: transaction,
      ),
    );
  }

  /// Whether [transaction] is plausibly the one the caller meant. An order that
  /// doesn't name a course can't contradict the hint, so it passes.
  static bool _matchesCourse(
    PaymentTransactionModel transaction,
    int? course,
  ) =>
      course == null ||
      transaction.courseId == null ||
      transaction.courseId == course;

  /// The order a course-only reference means: its latest *settled* payment
  /// (completed beats failed beats pending — a `transaction_completed`
  /// notification is about money that went through), newest first within that.
  static PaymentTransactionModel? _pickForCourse(
    List<PaymentTransactionModel> transactions,
    int courseId,
  ) {
    final mine = transactions.where((t) => t.courseId == courseId).toList();
    if (mine.isEmpty) return null;
    mine.sort((a, b) {
      final byStatus = _statusRank(b).compareTo(_statusRank(a));
      if (byStatus != 0) return byStatus;
      final aAt = a.createdAt, bAt = b.createdAt;
      if (aAt != null && bAt != null) return bAt.compareTo(aAt);
      return b.id.compareTo(a.id);
    });
    return mine.first;
  }

  static int _statusRank(PaymentTransactionModel t) =>
      t.isCompleted ? 2 : (t.isFailed ? 1 : 0);
}
