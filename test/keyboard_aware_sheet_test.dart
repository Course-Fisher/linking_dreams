// Regression tests for bottom sheets hidden behind the keyboard (the checkout
// sheet's coupon field, 15 Oct 2026): `showModalBottomSheet` pins a sheet to
// the bottom of the screen, so without [KeyboardAwareSheet] the keyboard opens
// straight over the field being typed into and the button below it.
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/feature/forum/presentation/widgets/report_sheet.dart';
import 'package:course_fisher/feature/wallet/cubit/index.dart';
import 'package:course_fisher/feature/wallet/presentation/widgets/manual_payment_sheet.dart';
import 'package:course_fisher/feature/wallet/services/index.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A phone-sized logical screen and a typical keyboard.
const Size _screen = Size(400, 800);
const double _keyboard = 320;

void _setScreen(WidgetTester tester, {double keyboard = 0}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = _screen
    ..viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(tester.view.reset);
}

/// Shaped like the checkout sheet: fixed header, a long scrolling body with a
/// text field at the end, and a footer with the CTA.
Widget _checkoutLikeSheet() => KeyboardAwareSheet(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(height: 60, child: Text('Checkout')),
      Flexible(
        child: SingleChildScrollView(
          child: Column(
            children: [
              for (var i = 0; i < 6; i++)
                SizedBox(height: 80, child: Text('Plan $i')),
              const TextField(key: Key('coupon')),
            ],
          ),
        ),
      ),
      ElevatedButton(onPressed: () {}, child: const Text('Continue')),
    ],
  ),
);

Future<void> _open(WidgetTester tester, WidgetBuilder builder) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: builder,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  navBarTests();

  const keyboardTop = 800 - _keyboard;

  testWidgets(
    'checkout-style sheet: focused field and CTA clear the keyboard',
    (tester) async {
      _setScreen(tester);
      await _open(tester, (_) => _checkoutLikeSheet());

      await tester.showKeyboard(find.byKey(const Key('coupon')));
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
      await tester.pumpAndSettle();

      final field = tester.getRect(find.byKey(const Key('coupon')));
      final cta = tester.getRect(find.text('Continue'));
      expect(field.bottom, lessThanOrEqualTo(keyboardTop), reason: 'coupon');
      expect(field.top, greaterThanOrEqualTo(0));
      expect(cta.bottom, lessThanOrEqualTo(keyboardTop), reason: 'CTA');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sheet sits at the bottom with no keyboard', (tester) async {
    _setScreen(tester);
    await _open(tester, (_) => _checkoutLikeSheet());
    // Not lifted when there's nothing to clear.
    expect(tester.getRect(find.byType(KeyboardAwareSheet)).bottom, 800);
  });

  testWidgets('report sheet stays above the keyboard', (tester) async {
    _setScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ReportSheet.show(context, subject: 'post'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.showKeyboard(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byType(TextField)).bottom,
      lessThanOrEqualTo(keyboardTop),
    );
    expect(tester.takeException(), isNull);
  });
}

class _NoopPaymentService implements PaymentService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _NoopManualService implements ManualPaymentService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// A 3-button / gesture nav bar the app draws behind (edge-to-edge).
const double _navBar = 48;

void _setScreenWithNavBar(WidgetTester tester) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = _screen
    ..padding = const FakeViewPadding(bottom: _navBar)
    ..viewPadding = const FakeViewPadding(bottom: _navBar);
  addTearDown(tester.view.reset);
}

/// "Payment under review" (15 Oct 2026): "Got it" sat half under the nav bar.
void navBarTests() {
  testWidgets('"Payment under review" button clears the nav bar', (
    tester,
  ) async {
    _setScreenWithNavBar(tester);
    final cubit = ManualCheckoutCubit(
      _NoopPaymentService(),
      _NoopManualService(),
    );
    addTearDown(cubit.close);
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    cubit.emit(
      const ManualCheckoutState(status: ManualCheckoutStatus.submitted),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ManualPaymentSheet.show(context, cubit),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Payment under review'), findsOneWidget);
    expect(
      // The whole button, not just its label — the label can clear the nav
      // bar while the button's lower edge is still under it.
      tester.getRect(find.widgetWithText(CustomButton, 'Got it')).bottom,
      lessThanOrEqualTo(800 - _navBar),
    );
  });
}
