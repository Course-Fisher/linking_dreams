import '../../../core/index.dart';
import '../models/index.dart';
import 'refund_service.dart';

class RefundServiceImpl implements RefundService {
  const RefundServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<RefundModel>> requestRefund({
    required int transactionId,
    required String reason,
  }) {
    return _apiClient.post<RefundModel>(
      ApiEndpoints.refunds,
      data: {'transactionId': transactionId, 'reason': reason.trim()},
      parser: (json) => _parseRefund(json, transactionId: transactionId),
    );
  }

  @override
  Future<Result<List<RefundModel>>> fetchMyRefunds({
    String? status,
    int limit = 100,
  }) {
    return _apiClient.get<List<RefundModel>>(
      ApiEndpoints.refunds,
      // `limit` is capped at 100 server-side; refund requests are rare enough
      // that one page is the whole history.
      queryParameters: {'limit': limit, 'status': ?status},
      // Paginated `{ data: [...] }` envelope or a bare array — see parseJsonList.
      parser: (json) => parseJsonList(json, RefundModel.fromJson),
    );
  }

  @override
  Future<Result<RefundModel>> fetchRefund(int id) {
    return _apiClient.get<RefundModel>(
      ApiEndpoints.refund(id),
      parser: _parseRefund,
    );
  }

  @override
  Future<Result<RefundModel?>> fetchRefundForTransaction(
    int transactionId,
  ) async {
    final result = await fetchMyRefunds();
    return result.when(
      success: (refunds) => Result.success(_newestFor(refunds, transactionId)),
      failure: Result.failure,
    );
  }

  /// The current request for an order: the newest one filed against it.
  static RefundModel? _newestFor(List<RefundModel> refunds, int transactionId) {
    final mine = refunds.where((r) => r.transactionId == transactionId).toList()
      ..sort((a, b) {
        final aAt = a.createdAt, bAt = b.createdAt;
        if (aAt != null && bAt != null) return bAt.compareTo(aAt);
        return b.id.compareTo(a.id);
      });
    return mine.isEmpty ? null : mine.first;
  }

  /// Tolerates a flat row, a `{ data: {...} }` envelope, or a
  /// `{ refund: {...} }` one. [transactionId] backfills the order when the
  /// response echoes only the refund itself.
  static RefundModel _parseRefund(dynamic json, {int? transactionId}) {
    final map = json as Map<String, dynamic>;
    final row = map['data'] is Map<String, dynamic>
        ? map['data'] as Map<String, dynamic>
        : map['refund'] is Map<String, dynamic>
        ? map['refund'] as Map<String, dynamic>
        : map;
    final refund = RefundModel.fromJson(row);
    if (refund.transactionId != null || transactionId == null) return refund;
    return RefundModel(
      id: refund.id,
      status: refund.status,
      transactionId: transactionId,
      reason: refund.reason,
      amount: refund.amount,
      adminRemarks: refund.adminRemarks,
      proofImage: refund.proofImage,
      createdAt: refund.createdAt,
      reviewedAt: refund.reviewedAt,
    );
  }
}
