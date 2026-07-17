import 'package:esewa_flutter_sdk/esewa_config.dart';
import 'package:esewa_flutter_sdk/esewa_flutter_sdk.dart';
import 'package:esewa_flutter_sdk/esewa_payment.dart';
import 'package:esewa_flutter_sdk/esewa_payment_success_result.dart';

import '../../../config/env/index.dart';
import '../../../core/index.dart';
import '../models/index.dart';

/// Thin wrapper over the eSewa mobile SDK.
///
/// [pay] launches the native eSewa payment sheet and reports the outcome back
/// through callbacks — it deliberately owns no `BuildContext`, snackbars or
/// navigation so the caller (cubit) decides what to do on success, failure or
/// cancellation. Environment and merchant credentials come from [AppConfig].
///
/// The SDK success callback is only a *trigger to verify* — the caller must
/// confirm server-side (`/payments/esewa/status/:providerRef`) before granting
/// access.
class EsewaService {
  const EsewaService();

  /// [onFailure] / [onCancel] receive the SDK's raw reason (the platform
  /// channel arguments, stringified) so the caller can surface *why* — the
  /// eSewa sheet closed. Empty string when the SDK gives nothing.
  void pay({
    required EsewaPaymentRequest request,
    required void Function(EsewaPaymentSuccessResult result) onSuccess,
    void Function(String reason)? onFailure,
    void Function(String reason)? onCancel,
  }) {
    final config = AppConfig.instance;
    AppLogger.i(
      'Init pay: env=${config.isProduction ? "live" : "test"} '
      'product=${request.productId} amount=${request.amount}',
      name: 'ESEWA',
    );
    try {
      EsewaFlutterSdk.initPayment(
        esewaConfig: EsewaConfig(
          environment: config.isProduction
              ? Environment.live
              : Environment.test,
          clientId: config.esewaClientId,
          secretId: config.esewaSecretId,
        ),
        esewaPayment: EsewaPayment(
          productId: request.productId,
          productName: request.productName,
          // Pass the backend's signed `total_amount` verbatim — the SDK
          // re-signs from it, so it must match the server's transaction
          // exactly (rounding "69.99" → "70" breaks amount verification).
          productPrice: request.amount,
          callbackUrl: request.callbackUrl ?? '',
        ),
        onPaymentSuccess: (result) {
          AppLogger.i('Payment success: ${result.refId}', name: 'ESEWA');
          onSuccess(result);
        },
        // The SDK hands these callbacks its raw arguments — keep them as the
        // failure/cancel reason for debugging instead of discarding them.
        onPaymentFailure: (data) {
          final reason = data?.toString() ?? 'Unknown error';
          AppLogger.e('Payment failed: $reason', name: 'ESEWA');
          onFailure?.call(reason);
        },
        onPaymentCancellation: (data) {
          final reason = data?.toString() ?? 'Cancelled by user';
          AppLogger.i('Payment cancelled: $reason', name: 'ESEWA');
          onCancel?.call(reason);
        },
      );
    } catch (e, s) {
      AppLogger.e('Init failed', name: 'ESEWA', error: e, stackTrace: s);
      onFailure?.call('Init failed: $e');
    }
  }
}
