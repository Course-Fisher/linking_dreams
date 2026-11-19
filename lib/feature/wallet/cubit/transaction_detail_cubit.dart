import 'dart:typed_data';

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
  TransactionDetailCubit(this._service, this._refundService)
    : super(const TransactionDetailState());

  final PaymentService _service;

  /// Read-only here: this screen shows whether a refund was already requested
  /// and where it stands. Filing one is the request sheet's job
  /// ([RefundRequestCubit]); [applyRefund] folds the result back in.
  final RefundService _refundService;

  /// Log tag shared with the notification resolver, so one grep for `NOTIFY`
  /// follows a tap from the row all the way to the order it landed on.
  static const String _tag = 'NOTIFY';

  /// The id the *caller* opened this screen with, which is not the same as the
  /// id it resolved to. Null when the screen was addressed by course, and a
  /// refresh then repeats the course lookup rather than switching to a
  /// by-id fetch the caller never asked for.
  int? _requestedTransactionId;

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
    _requestedTransactionId = transactionId;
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
        await _emitTransaction(transaction, courseId: courseId);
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

    // One server-filtered call — the course's own order — rather than pulling
    // every transaction down and sifting for it here.
    final recovered = await _service.fetchTransactionForCourse(courseId);
    if (isClosed) return;
    final match = recovered.when(
      success: (transaction) => transaction,
      failure: (f) {
        // "This course has no order" is what the friendlier copy below is for;
        // only a real failure (offline, server) is worth surfacing verbatim.
        if (f is! NotFoundFailure) failure ??= f;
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
    await _emitTransaction(match, courseId: courseId);
  }

  Future<void> refresh() async {
    final id = _requestedTransactionId;
    final courseId = state.courseId;
    if (id == null && courseId == null) return;
    await load(transactionId: id, courseId: courseId);
  }

  Future<void> _emitTransaction(
    PaymentTransactionModel transaction, {
    int? courseId,
  }) async {
    safeEmit(
      TransactionDetailState(
        status: TransactionDetailStatus.success,
        // The *resolved* id — what the screen displays and links out to. A
        // refresh doesn't read it; that follows how the caller addressed this
        // screen (see [_requestedTransactionId]).
        transactionId: transaction.id,
        courseId: transaction.courseId ?? courseId,
        transaction: transaction,
      ),
    );
    await Future.wait([_loadRefund(transaction), _loadListFields(transaction)]);
  }

  /// `canRequestRefund` and `refundStatus` are only sent on `GET
  /// /transactions`, not on the single-order endpoint this screen loads from —
  /// so the order's own list row is looked up and folded in. Best effort: on
  /// failure the refund card falls back to the client-side rules.
  Future<void> _loadListFields(PaymentTransactionModel transaction) async {
    if (transaction.canRequestRefund != null) return;
    final result = await _service.fetchMyTransactions();
    if (isClosed) return;
    final rows = result.dataOrNull;
    if (rows == null) return;
    for (final row in rows) {
      if (row.id != transaction.id) continue;
      final current = state.transaction;
      if (current == null || current.id != row.id) return;
      safeEmit(state.copyWith(transaction: current.withListFields(row)));
      return;
    }
  }

  /// Looks up the refund request filed against this order, so the screen can
  /// show where it stands instead of offering to file a second one.
  ///
  /// Runs *after* the order is on screen and never fails it: an order that
  /// can't be refunded has nothing to look up, and a lookup that errors leaves
  /// [TransactionDetailState.refund] null — the request card then shows, and
  /// the server refuses a duplicate with a message of its own.
  Future<void> _loadRefund(PaymentTransactionModel transaction) async {
    // `refunded` as much as `completed`: an order that's already been paid
    // back is precisely when the request behind it is worth reading.
    if (!transaction.isCompleted && !transaction.isRefunded) {
      safeEmit(state.copyWith(refundChecked: true));
      return;
    }
    final result = await _refundService.fetchRefundForTransaction(
      transaction.id,
    );
    if (isClosed) return;
    final refund = result.dataOrNull;
    if (result.isFailure) {
      AppLogger.i(
        '  refund lookup for order #${transaction.id} failed — '
        'showing the request card',
        name: _tag,
      );
    }
    safeEmit(state.copyWith(refund: refund, refundChecked: true));
  }

  /// The invoice PDF for the order on screen. Only worth calling when
  /// [PaymentTransactionModel.invoiceAvailable] — the endpoint answers `400`
  /// for anything that isn't an approved payment.
  Future<Result<Uint8List>> downloadInvoice() async {
    final id = state.transaction?.id;
    if (id == null) {
      return const Result.failure(Failure.notFound('Payment not found.'));
    }
    return _service.downloadInvoice(id);
  }

  /// Folds a just-filed request into the screen, so the refund card flips from
  /// "request one" to "under review" without a re-fetch.
  void applyRefund(RefundModel refund) {
    if (state.status != TransactionDetailStatus.success) return;
    safeEmit(state.copyWith(refund: refund, refundChecked: true));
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
}
