import 'dart:io' show Platform;

import 'package:esewa_flutter_sdk/esewa_config.dart';
import 'package:esewa_flutter_sdk/esewa_flutter_sdk.dart';
import 'package:esewa_flutter_sdk/esewa_payment.dart';
import 'package:esewa_flutter_sdk/esewa_payment_success_result.dart';

import '../../../core/index.dart';
import '../models/index.dart';

/// Thin wrapper over the eSewa Mobile SDK.
///
/// [pay] launches the native eSewa sheet and reports the outcome back through
/// callbacks — it deliberately owns no `BuildContext`, snackbars or navigation
/// so the caller (cubit) decides what to do next.
///
/// **Everything comes from the backend.** Credentials, environment, the final
/// `productPrice` and the `productId` all ride in on the [EsewaSdkPayment] the
/// server minted (`POST /enrollments/intent` / `/payments/esewa_sdk/initiate`) —
/// nothing is read from local config or recomputed, so the SDK pays exactly the
/// transaction the server will verify.
///
/// The SDK's success/failure/cancel callback is only a *signal* — the caller
/// must confirm server-side (`GET /payments/esewa_sdk/status/:providerRef`)
/// before granting access, and should poll on **all three** callbacks.
class EsewaService {
  const EsewaService();

  void pay({
    required EsewaSdkPayment payment,
    required void Function(EsewaPaymentSuccessResult result) onSuccess,
    void Function(String reason)? onFailure,
    void Function(String reason)? onCancel,
  }) {
    // The plugin is unregistered for iOS (see esewa_flutter_sdk/pubspec.yaml —
    // the vendored EsewaSDK.framework needs a newer Xcode than we can build
    // with). `initPayment` fires its method call *without awaiting it*, so the
    // resulting MissingPluginException would land as an unhandled async error
    // and none of the three callbacks would ever run — parking CheckoutCubit in
    // `awaitingGateway` forever. Fail fast so the caller still verifies
    // server-side and reports an honest outcome.
    if (Platform.isIOS) {
      AppLogger.e(
        'SDK disabled on iOS — see esewa_flutter_sdk/pubspec.yaml',
        name: 'ESEWA',
      );
      onFailure?.call('eSewa SDK is unavailable on iOS in this build');
      return;
    }
    AppLogger.i(
      'Init pay: env=${payment.environment} product=${payment.productId} '
      'price=${payment.productPrice}',
      name: 'ESEWA',
    );
    try {
      EsewaFlutterSdk.initPayment(
        esewaConfig: EsewaConfig(
          // Environment is server-driven, not derived from the build flavour.
          environment: payment.environment.toLowerCase() == 'live'
              ? Environment.live
              : Environment.test,
          clientId: payment.clientId,
          secretId: payment.secretId,
        ),
        esewaPayment: EsewaPayment(
          productId: payment.productId,
          productName: payment.productName,
          // Server's final payable amount — passed verbatim (rounding or
          // recomputing it breaks the backend's amount verification).
          productPrice: payment.productPrice,
          callbackUrl: '',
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
