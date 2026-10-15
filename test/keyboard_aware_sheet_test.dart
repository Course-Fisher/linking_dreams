// Regression tests for bottom sheets hidden behind the keyboard (the checkout
// sheet's coupon field, 15 Oct 2026): `showModalBottomSheet` pins a sheet to
// the bottom of the screen, so without [KeyboardAwareSheet] the keyboard opens
// straight over the field being typed into and the button below it.
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/feature/forum/presentation/widgets/report_sheet.dart';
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
  const keyboardTop = 800 - _keyboard;

  testWidgets('checkout-style sheet: focused field and CTA clear the keyboard', (
    tester,
  ) async {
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
  });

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
