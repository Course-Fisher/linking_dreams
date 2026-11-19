import 'dart:typed_data';

// Regression tests for the eSewa checkout flow.
//
// The key one guards a bug where `confirmPayment()` bailed on `state.isBusy`
// (which counts `awaitingGateway`) — so the eSewa success callback never
// reached the authoritative status/verify API and the course never unlocked.
import 'package:esewa_flutter_sdk/esewa_payment_success_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/wallet/index.dart';

class _FakePaymentService implements PaymentService {
  @override
  Future<Result<Uint8List>> downloadInvoice(int id) async =>
      const Result.failure(Failure.unknown('not in this fake'));

  _FakePaymentService({
    this.granted = true,
    this.intentConflict = false,
    this.pending = const [],
    this.pendingLookupFails = false,
  });

  final bool granted;

  /// When true, the *first* `intent` call returns a 409 (a pending order
  /// already exists) — the case the app recovers from via
  /// [fetchPendingTransactions], then a follow-up `intent` call, which is
  /// idempotent for a pending order and succeeds.
  final bool intentConflict;

  /// What `/transactions/my?status=pending` returns during recovery.
  final List<PaymentTransactionModel> pending;

  /// When true that recovery lookup errors instead of answering — "no pending
  /// order" and "couldn't find out" must not be read as the same thing.
  final bool pendingLookupFails;

  int statusCalls = 0;
  int pendingLookups = 0;
  int intentCalls = 0;
  int initiateCalls = 0;

  EsewaSdkPayment _sdkConfig(String productId) => EsewaSdkPayment(
    provider: 'esewa_sdk',
    environment: 'test',
    clientId: 'client',
    secretId: 'secret',
    productId: productId,
    productName: 'Flutter Masterclass',
    productPrice: '1125',
  );

  @override
  Future<Result<EnrollmentIntentResult>> createEnrollmentIntent({
    required int courseId,
    String mode = 'full',
    List<int>? sectionIds,
    List<int>? bundleIds,
    String? couponCode,
    String provider = 'esewa_sdk',
  }) async {
    intentCalls++;
    if (intentConflict && intentCalls == 1) {
      return const Result.failure(
        ServerFailure(
          statusCode: 409,
          message:
              'You already have a pending enrollment request for this course',
        ),
      );
    }
    return Result.success(
      EnrollmentIntentResult(
        status: 'pending',
        isFree: false,
        transaction: const PaymentTransactionModel(id: 3300, status: 'pending'),
        payment: _sdkConfig('ESEWA_SDK-3300-9f3ac1b2'),
      ),
    );
  }

  @override
  Future<Result<EsewaSdkPayment>> initiatePayment({
    required int transactionId,
    String provider = 'esewa_sdk',
  }) async {
    initiateCalls++;
    // A fresh attempt returns a NEW providerRef on the same order.
    return Result.success(_sdkConfig('ESEWA_SDK-$transactionId-retry'));
  }

  @override
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa_sdk',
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

  @override
  Future<Result<List<PaymentTransactionModel>>>
  fetchPendingTransactions() async {
    pendingLookups++;
    if (pendingLookupFails) {
      return const Result.failure(NetworkFailure('No connection'));
    }
    return Result.success(pending);
  }

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchMyTransactions({
    String? status,
  }) async {
    // Unused by checkout — the transaction detail screen recovers with it.
    return Result.success(pending);
  }

  @override
  Future<Result<PaymentTransactionModel>> fetchTransactionForCourse(
    int courseId,
  ) async {
    return Result.success(
      PaymentTransactionModel(id: 1, status: 'pending', courseId: courseId),
    );
  }

  @override
  Future<Result<PaymentTransactionModel>> fetchTransaction(int id) async {
    // Unused by checkout — it exists for the transaction detail screen.
    return Result.success(PaymentTransactionModel(id: id, status: 'pending'));
  }
}

/// Opens no real sheet — the test drives the success callback by calling
/// [CheckoutCubit.confirmPayment] itself (exactly what `onSuccess` does).
class _NoopEsewa extends EsewaService {
  const _NoopEsewa();

  @override
  void pay({
    required EsewaSdkPayment payment,
    required void Function(EsewaPaymentSuccessResult result) onSuccess,
    void Function(String reason)? onFailure,
    void Function(String reason)? onCancel,
  }) {}
}

void main() {
  test(
    'success → confirmPayment verifies from awaitingGateway and unlocks',
    () async {
      final service = _FakePaymentService(granted: true);
      final cubit = CheckoutCubit(service, const _NoopEsewa());

      await cubit.startCheckout(42, productName: 'Flutter Masterclass');
      expect(cubit.state.status, CheckoutStatus.awaitingGateway);

      // Simulate the eSewa SDK success callback.
      await cubit.confirmPayment();

      // The authoritative status API was actually hit, and access unlocked.
      expect(service.statusCalls, greaterThan(0));
      expect(cubit.state.status, CheckoutStatus.unlocked);
    },
  );

  test('failed status → paymentFailed (retry offered)', () async {
    final service = _FakePaymentService(granted: false);
    final cubit = CheckoutCubit(service, const _NoopEsewa());

    await cubit.startCheckout(42);
    await cubit.confirmPayment();

    expect(service.statusCalls, greaterThan(0));
    expect(cubit.state.status, CheckoutStatus.paymentFailed);
  });

  test(
    'intent 409 → recovers the pending order and resumes checkout',
    () async {
      // A prior attempt left a pending order for course 42; `intent` now 409s.
      final service = _FakePaymentService(
        intentConflict: true,
        pending: const [
          PaymentTransactionModel(id: 3300, status: 'pending', courseId: 42),
        ],
      );
      final cubit = CheckoutCubit(service, const _NoopEsewa());

      await cubit.startCheckout(42, productName: 'Flutter Masterclass');

      // Recovered the order from /transactions/my and opened a fresh attempt
      // on it via `initiate` (not a second `intent`, which would 409 again) —
      // the user lands on the SDK sheet again.
      expect(service.pendingLookups, 1);
      expect(service.intentCalls, 1);
      expect(service.initiateCalls, 1);
      expect(cubit.state.status, CheckoutStatus.awaitingGateway);

      // The recovered order id flows through to verification.
      await cubit.confirmPayment();
      expect(cubit.state.status, CheckoutStatus.unlocked);
    },
  );

  test(
    'intent 409 with no matching pending order → alreadyEnrolled, not failure',
    () async {
      // 409 for the *other* reason: nothing to resume, so the conflict is an
      // enrollment the student already holds. The screen's job then is to
      // re-check and open the course — not to show "Already enrolled in this
      // course" in red underneath an "Enroll" button it should never have
      // drawn. `docs/payment_api.md` reads the empty pending list the same way.
      final service = _FakePaymentService(
        intentConflict: true,
        pending: const [],
      );
      final cubit = CheckoutCubit(service, const _NoopEsewa());

      await cubit.startCheckout(42);

      expect(service.pendingLookups, 1);
      expect(service.intentCalls, 1);
      expect(service.initiateCalls, 0);
      expect(cubit.state.status, CheckoutStatus.alreadyEnrolled);
      // The server's 409 rides along: the screen shows its message rather
      // than deciding "You're already enrolled" on its own.
      expect(cubit.state.failure, isA<ServerFailure>());
    },
  );

  test(
    'intent 409 whose pending lookup itself fails → stays a failure',
    () async {
      // An empty pending list means "already enrolled"; a lookup that *failed*
      // means nothing at all. Reading the second as the first would tell a
      // student with an unfinished payment that they already own the course,
      // and strand the order they could have resumed.
      final service = _FakePaymentService(
        intentConflict: true,
        pendingLookupFails: true,
      );
      final cubit = CheckoutCubit(service, const _NoopEsewa());

      await cubit.startCheckout(42);

      expect(service.pendingLookups, 1);
      expect(cubit.state.status, CheckoutStatus.failure);
      expect(cubit.state.failure, isA<ServerFailure>());
    },
  );
}
