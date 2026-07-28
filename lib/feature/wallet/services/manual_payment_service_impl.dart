import 'dart:io';

import 'package:dio/dio.dart';

import '../../../core/index.dart';
import '../models/index.dart';
import 'manual_payment_service.dart';

class ManualPaymentServiceImpl implements ManualPaymentService {
  const ManualPaymentServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<PaymentQrModel>> fetchPaymentQr() {
    return _apiClient.get<PaymentQrModel>(
      ApiEndpoints.paymentQr,
      parser: (json) => PaymentQrModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<PaymentTransactionModel>> submitPaymentProof({
    required int transactionId,
    required File file,
    required String phoneNumber,
  }) async {
    final formData = FormData.fromMap({
      'phoneNumber': phoneNumber,
      'file': await MultipartFile.fromFile(
        file.path,
        filename: file.uri.pathSegments.last,
        contentType: MultipartFile.lookupMediaType(file.path),
      ),
    });
    return _apiClient.post<PaymentTransactionModel>(
      ApiEndpoints.transactionPaymentProof(transactionId),
      data: formData,
      parser: (json) {
        // Tolerate a `{ transaction: {...} }` envelope or a flat body.
        final map = json as Map<String, dynamic>;
        final transaction = map['transaction'] is Map<String, dynamic>
            ? map['transaction'] as Map<String, dynamic>
            : map;
        return PaymentTransactionModel.fromJson(transaction);
      },
    );
  }

  @override
  Future<Result<PaymentTransactionModel>> fetchTransaction(int transactionId) {
    return _apiClient.get<PaymentTransactionModel>(
      ApiEndpoints.transaction(transactionId),
      parser: (json) {
        final map = json as Map<String, dynamic>;
        final transaction = map['transaction'] is Map<String, dynamic>
            ? map['transaction'] as Map<String, dynamic>
            : map;
        return PaymentTransactionModel.fromJson(transaction);
      },
    );
  }
}
