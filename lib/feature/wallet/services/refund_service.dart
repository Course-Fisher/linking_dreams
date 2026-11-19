import '../../../core/index.dart';
import '../models/index.dart';

/// The student's side of refunds (`/refunds`) — **request only**.
///
/// There is deliberately no approve/reject/cancel here: the API exposes none
/// to students. A request is filed, an admin reviews it out of band and
/// contacts the student, and the app finds out either through a
/// `refund_approved` / `refund_rejected` notification or by re-reading the
/// request. Everything past [requestRefund] is read-only.
abstract interface class RefundService {
  /// `POST /refunds` — file a request against one of the caller's own
  /// **completed** transactions. [reason] must be at least
  /// `RefundPolicy.minReasonLength` characters (the API's own floor).
  ///
  /// Filing is not refunding: the order stays as it is until staff rule on it.
  Future<Result<RefundModel>> requestRefund({
    required int transactionId,
    required String reason,
  });

  /// `GET /refunds` — the caller's requests, optionally narrowed to one
  /// [status] (`pending` / `approved` / `rejected`).
  Future<Result<List<RefundModel>>> fetchMyRefunds({
    String? status,
    int limit = 100,
  });

  /// `GET /refunds/:id` — one request.
  Future<Result<RefundModel>> fetchRefund(int id);

  /// The request filed against [transactionId], or a `null` payload when there
  /// is none. There's no server-side filter by transaction, so this reads the
  /// list and picks the newest match — safe either way, since an order id
  /// belongs to exactly one student.
  Future<Result<RefundModel?>> fetchRefundForTransaction(int transactionId);
}
