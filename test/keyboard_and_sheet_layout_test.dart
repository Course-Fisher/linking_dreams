// Regression tests for two layout bugs that made forms unusable:
//
//  1. A CTA in `Scaffold.bottomNavigationBar` sat *underneath* the keyboard.
//     Flutter's `_ScaffoldLayout` subtracts the keyboard inset only when sizing
//     the body — `bottomNavigationBar` is positioned at `size.height -
//     bottomWidgetsHeight`, i.e. the physical bottom — so "Post" on the forum
//     compose screen could not be tapped once a field was focused.
//  2. Tapping outside a field didn't dismiss the keyboard. Flutter only
//     unfocuses on an outside tap on desktop, so on mobile the keyboard stayed
//     up and kept covering things.
import 'package:course_fisher/config/index.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The default test surface is 800×600.
const double _screenHeight = 600;
const double _keyboardHeight = 300;

Widget _scaffoldWithFooter({
  required EdgeInsets viewInsets,
  EdgeInsets? padding,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        viewInsets: viewInsets,
        padding: padding ?? EdgeInsets.zero,
      ),
      child: Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: KeyboardAwareFooter(
          child: ElevatedButton(onPressed: () {}, child: const Text('Post')),
        ),
      ),
    ),
  );
}

void main() {
  group('KeyboardAwareFooter', () {
    testWidgets('lifts its CTA clear of an open keyboard', (tester) async {
      await tester.pumpWidget(
        _scaffoldWithFooter(
          viewInsets: const EdgeInsets.only(bottom: _keyboardHeight),
        ),
      );

      final button = tester.getRect(find.text('Post'));
      // The whole point: the button must sit above the keyboard, not under it.
      expect(
        button.bottom,
        lessThanOrEqualTo(_screenHeight - _keyboardHeight),
        reason: 'CTA is hidden behind the keyboard — the original bug',
      );
    });

    testWidgets('sits at the bottom when no keyboard is showing', (
      tester,
    ) async {
      await tester.pumpWidget(_scaffoldWithFooter(viewInsets: EdgeInsets.zero));

      final button = tester.getRect(find.text('Post'));
      // Still pinned to the bottom — the lift must not leak a permanent gap.
      expect(button.bottom, greaterThan(_screenHeight - 100));
    });

    testWidgets('clears the gesture bar when there is no keyboard', (
      tester,
    ) async {
      await tester.pumpWidget(
        _scaffoldWithFooter(
          viewInsets: EdgeInsets.zero,
          padding: const EdgeInsets.only(bottom: 34), // home indicator
        ),
      );

      final button = tester.getRect(find.text('Post'));
      expect(
        button.bottom,
        lessThanOrEqualTo(_screenHeight - 34),
        reason: 'CTA overlaps the home indicator',
      );
    });
  });

  group('DismissKeyboardOnTap', () {
    testWidgets('a tap on empty space unfocuses the field', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              DismissKeyboardOnTap(child: child ?? const SizedBox.shrink()),
          home: Scaffold(
            body: Column(
              children: [
                TextField(focusNode: node),
                const SizedBox(key: Key('blank'), height: 200, width: 200),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(node.hasFocus, isTrue);

      // `warnIfMissed: false` because missing is precisely the point: a bare
      // SizedBox paints nothing and claims no gesture, so the tap falls through
      // to the root detector — which is the behaviour under test.
      await tester.tap(find.byKey(const Key('blank')), warnIfMissed: false);
      await tester.pump();
      expect(
        node.hasFocus,
        isFalse,
        reason: 'tapping outside the field should dismiss the keyboard',
      );
    });

    testWidgets('does not swallow taps meant for buttons', (tester) async {
      // The root detector is translucent and competes in the gesture arena;
      // the innermost recognizer must still win, or every button in the app
      // would stop responding.
      var taps = 0;

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              DismissKeyboardOnTap(child: child ?? const SizedBox.shrink()),
          home: Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => taps++,
                child: const Text('Tap me'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Tap me'));
      await tester.pump();
      expect(taps, 1);
    });
  });
}
