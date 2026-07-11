// Regression tests for the eSewa checkout flow.
//
// The key one guards a bug where `confirmPayment()` bailed on `state.isBusy`
// (which counts `awaitingGateway`) — so the eSewa success callback never
// reached the authoritative status/verify API and the course never unlocked.
import 'package:esewa_flutter_sdk/esewa_payment_success_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linking_dreams/core/index.dart';
import 'package:linking_dreams/feature/wallet/index.dart';

class _FakePaymentService implements PaymentService {
  _FakePaymentService({this.granted = true});

  final bool granted;
  int statusCalls = 0;

  @override
  Future<Result<EnrollmentIntentResult>> createEnrollmentIntent({
    required int courseId,
    String mode = 'full',
    List<int>? sectionIds,
    String? couponCode,
    String provider = 'esewa',
  }) async {
    return const Result.success(
      EnrollmentIntentResult(
        status: 'pending',
        isFree: false,
        transaction: PaymentTransactionModel(id: 3300, status: 'pending'),
        payment: GatewayPaymentModel(
          provider: 'esewa',
          method: 'POST',
          url: 'https://gateway.test/form',
          fields: {'transaction_uuid': 'ESEWA-3300-abc'},
        ),
      ),
    );
  }

  @override
  Future<Result<GatewayPaymentModel>> initiatePayment({
    required int transactionId,
    String provider = 'esewa',
  }) async {
    return const Result.success(
      GatewayPaymentModel(
        provider: 'esewa',
        method: 'POST',
        url: 'https://gateway.test/form',
        fields: {'transaction_uuid': 'ESEWA-3300-retry'},
      ),
    );
  }

  @override
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa',
  }) async {
    statusCalls++;
    return Result.success(
      PaymentStatusModel(
        providerRef: providerRef,
        paymentStatus: granted ? 'completed' : 'failed',
        accessGranted: granted,
      ),
    );
  }
}

/// Opens no real sheet — the test drives the success callback by calling
/// [CheckoutCubit.confirmPayment] itself (exactly what `onSuccess` does).
class _NoopEsewa extends EsewaService {
  const _NoopEsewa();

  @override
  void pay({
    required EsewaPaymentRequest request,
    required void Function(EsewaPaymentSuccessResult result) onSuccess,
    void Function()? onFailure,
    void Function()? onCancel,
  }) {}
}

void main() {
  test('success → confirmPayment verifies from awaitingGateway and unlocks', () async {
    final service = _FakePaymentService(granted: true);
    final cubit = CheckoutCubit(service, const _NoopEsewa());

    await cubit.startCheckout(42, productName: 'Flutter Masterclass');
    expect(cubit.state.status, CheckoutStatus.awaitingGateway);

    // Simulate the eSewa SDK success callback.
    await cubit.confirmPayment();

    // The authoritative status API was actually hit, and access unlocked.
    expect(service.statusCalls, greaterThan(0));
    expect(cubit.state.status, CheckoutStatus.unlocked);
  });

  test('failed status → paymentFailed (retry offered)', () async {
    final service = _FakePaymentService(granted: false);
    final cubit = CheckoutCubit(service, const _NoopEsewa());

    await cubit.startCheckout(42);
    await cubit.confirmPayment();

    expect(service.statusCalls, greaterThan(0));
    expect(cubit.state.status, CheckoutStatus.paymentFailed);
  });
}
