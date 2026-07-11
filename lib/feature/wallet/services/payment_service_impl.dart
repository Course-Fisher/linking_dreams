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
    String? couponCode,
    String provider = 'esewa',
  }) {
    return _apiClient.post<EnrollmentIntentResult>(
      ApiEndpoints.enrollmentIntent,
      data: {
        'courseId': courseId,
        // Section-only (partial) purchases send `sectionIds` and omit `mode`.
        if (sectionIds != null && sectionIds.isNotEmpty)
          'sectionIds': sectionIds
        else
          'mode': mode,
        if (couponCode != null && couponCode.isNotEmpty)
          'couponCode': couponCode,
        'provider': provider,
      },
      parser: (json) =>
          EnrollmentIntentResult.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<GatewayPaymentModel>> initiatePayment({
    required int transactionId,
    String provider = 'esewa',
  }) {
    return _apiClient.post<GatewayPaymentModel>(
      ApiEndpoints.paymentInitiate(provider),
      data: {'transactionId': transactionId},
      // The docs describe "the same `payment` object as the intent response" —
      // accept it either nested under `payment` or as the body itself.
      parser: (json) {
        final map = json as Map<String, dynamic>;
        final payment = map['payment'] is Map<String, dynamic>
            ? map['payment'] as Map<String, dynamic>
            : map;
        return GatewayPaymentModel.fromJson(payment);
      },
    );
  }

  @override
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa',
  }) {
    return _apiClient.get<PaymentStatusModel>(
      ApiEndpoints.paymentStatus(provider, providerRef),
      parser: (json) =>
          PaymentStatusModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchPendingTransactions() {
    return _apiClient.get<List<PaymentTransactionModel>>(
      ApiEndpoints.myTransactions,
      queryParameters: {'status': 'pending'},
      // Paginated `{ data: [...] }` envelope (or a bare array) — see parseJsonList.
      parser: (json) => parseJsonList(json, PaymentTransactionModel.fromJson),
    );
  }
}
