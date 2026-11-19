import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/index.dart';
import '../models/index.dart';
import 'payment_service.dart';

class PaymentServiceImpl implements PaymentService {
  const PaymentServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<EnrollmentIntentResult>> createEnrollmentIntent({
    required int courseId,
    String mode = 'full',
    List<int>? sectionIds,
    List<int>? bundleIds,
    String? couponCode,
    String provider = 'esewa_sdk',
  }) {
    return _apiClient.post<EnrollmentIntentResult>(
      ApiEndpoints.enrollmentIntent,
      data: {
        'courseId': courseId,
        // Section-only (partial) purchases send `sectionIds` and omit `mode`.
        // Bundle purchases send `bundleIds` and omit `mode`.
        if (sectionIds != null && sectionIds.isNotEmpty)
          'sectionIds': sectionIds
        else if (bundleIds != null && bundleIds.isNotEmpty)
          'bundleIds': bundleIds
        else
          'mode': mode,
        if (couponCode != null && couponCode.isNotEmpty)
          'couponCode': couponCode,
        // Required: mobile pays via the SDK, so this must be `esewa_sdk`.
        'provider': provider,
      },
      parser: (json) =>
          EnrollmentIntentResult.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<EsewaSdkPayment>> initiatePayment({
    required int transactionId,
    String provider = 'esewa_sdk',
  }) {
    return _apiClient.post<EsewaSdkPayment>(
      ApiEndpoints.paymentInitiate(provider),
      data: {'transactionId': transactionId},
      parser: (json) {
        // Response wraps the fresh SDK config in `payment` (tolerate a flat body).
        final map = json as Map<String, dynamic>;
        final payment = map['payment'] is Map<String, dynamic>
            ? map['payment'] as Map<String, dynamic>
            : map;
        return EsewaSdkPayment.fromJson(payment);
      },
    );
  }

  @override
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa_sdk',
  }) {
    return _apiClient.get<PaymentStatusModel>(
      ApiEndpoints.paymentStatus(provider, providerRef),
      parser: (json) =>
          PaymentStatusModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchPendingTransactions() =>
      fetchMyTransactions(status: 'pending');

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchMyTransactions({
    String? status,
  }) {
    return _apiClient.get<List<PaymentTransactionModel>>(
      ApiEndpoints.transactions,
      queryParameters: {'status': ?status},
      // Paginated `{ data: [...] }` envelope (or a bare array) — see parseJsonList.
      parser: (json) => parseJsonList(json, PaymentTransactionModel.fromJson),
    );
  }

  @override
  Future<Result<PaymentTransactionModel>> fetchTransactionForCourse(
    int courseId,
  ) async {
    final result = await _apiClient.get<List<PaymentTransactionModel>>(
      ApiEndpoints.transactions,
      queryParameters: {'courseId': courseId},
      parser: (json) => parseJsonList(json, PaymentTransactionModel.fromJson),
    );
    return result.when(
      success: (transactions) {
        final match = _pickForCourse(transactions);
        return match == null
            ? const Result.failure(
                Failure.notFound('No transaction found for this course.'),
              )
            : Result.success(match);
      },
      failure: Result.failure,
    );
  }

  /// The order to show when a course has more than one — a failed attempt
  /// followed by the one that went through, say. A settled order beats an
  /// in-flight one, and the most recent beats an older one.
  static PaymentTransactionModel? _pickForCourse(
    List<PaymentTransactionModel> transactions,
  ) {
    if (transactions.isEmpty) return null;
    final sorted = [...transactions]
      ..sort((a, b) {
        final byStatus = _statusRank(b).compareTo(_statusRank(a));
        if (byStatus != 0) return byStatus;
        final aAt = a.createdAt, bAt = b.createdAt;
        if (aAt != null && bAt != null) return bAt.compareTo(aAt);
        return b.id.compareTo(a.id);
      });
    return sorted.first;
  }

  static int _statusRank(PaymentTransactionModel t) =>
      t.isCompleted ? 2 : (t.isFailed ? 1 : 0);

  @override
  Future<Result<PaymentTransactionModel>> fetchTransaction(int id) {
    return _apiClient.get<PaymentTransactionModel>(
      ApiEndpoints.transaction(id),
      parser: (json) {
        // Tolerate both the flat row and a `{ data: {...} }` envelope.
        final map = json as Map<String, dynamic>;
        final row = map['data'] is Map<String, dynamic>
            ? map['data'] as Map<String, dynamic>
            : map;
        return PaymentTransactionModel.fromJson(row);
      },
    );
  }

  @override
  Future<Result<Uint8List>> downloadInvoice(int id) async {
    // A PDF, not JSON — so this goes through the raw client with a bytes
    // response type rather than the JSON-parsing helpers.
    try {
      final response = await _apiClient.raw.get<List<int>>(
        ApiEndpoints.transactionInvoice(id),
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        return const Result.failure(
          Failure.unknown('The invoice came back empty. Please try again.'),
        );
      }
      return Result.success(Uint8List.fromList(bytes));
    } catch (e) {
      return Result.failure(mapErrorToFailure(e));
    }
  }
}
