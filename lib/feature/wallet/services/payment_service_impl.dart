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
    final listResult = await fetchMyTransactions();
    return listResult.when(
      success: (transactions) {
        final matches =
            transactions.where((t) => t.courseId == courseId).toList()
              ..sort((a, b) => b.id.compareTo(a.id));
        if (matches.isNotEmpty) {
          return Result.success(matches.first);
        }
        return const Result.failure(
          Failure.notFound('No transaction found for this course.'),
        );
      },
      failure: (failure) => Result.failure(failure),
    );
  }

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
}
