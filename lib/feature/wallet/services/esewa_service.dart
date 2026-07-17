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

  void pay({
    required EsewaPaymentRequest request,
    required void Function(EsewaPaymentSuccessResult result) onSuccess,
    void Function()? onFailure,
    void Function()? onCancel,
  }) {
    final config = AppConfig.instance;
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
          // eSewa expects a whole-rupee string amount.
          productPrice: request.amount.toStringAsFixed(0),
          callbackUrl: request.callbackUrl ?? '',
        ),
        onPaymentSuccess: (result) {
          AppLogger.i('Payment success: ${result.refId}', name: 'ESEWA');
          onSuccess(result);
        },
        // The SDK hands these callbacks its raw arguments; we don't need them.
        onPaymentFailure: (_) {
          AppLogger.e('Payment failed', name: 'ESEWA');
          onFailure?.call();
        },
        onPaymentCancellation: (_) {
          AppLogger.i('Payment cancelled', name: 'ESEWA');
          onCancel?.call();
        },
      );
    } catch (e, s) {
      AppLogger.e('Init failed', name: 'ESEWA', error: e, stackTrace: s);
      onFailure?.call();
    }
  }
}
