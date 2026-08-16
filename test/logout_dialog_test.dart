// The logout confirmation used to render Cancel stacked *above* a full-width
// Log out button. The cause is in the theme, not the dialog: `filledButtonTheme`
// sets `minimumSize: Size.fromHeight(48.h)`, whose width is `double.infinity`.
// An AlertDialog measures its `actions` in an OverflowBar against loose
// constraints, so that button can never share a line with anything and the bar
// falls back to its vertical layout.
//
// These tests pin the fixed geometry, and the reason it was broken — so a
// future dialog that goes back to two loose actions fails here rather than in a
// screenshot.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/feature/profile/presentation/screens/profile_screen.dart';

void main() {
  /// Pumps [child] inside the real app theme (which is where the button sizing
  /// under test comes from) and its ScreenUtil setup.
  Future<void> pumpThemed(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (context, _) => MaterialApp(
          theme: lightTheme(context),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(
    WidgetTester tester, {
    Future<void> Function()? onConfirm,
  }) async {
    await pumpThemed(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showLogoutConfirmation(
            context,
            onConfirm: onConfirm ?? () async {},
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('Cancel and Log out share one line', (tester) async {
    await openDialog(tester);

    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final logout = tester.getRect(find.widgetWithText(FilledButton, 'Log out'));

    // Same line: identical vertical extent, and side by side horizontally.
    expect(cancel.top, moreOrLessEquals(logout.top, epsilon: 0.5));
    expect(cancel.bottom, moreOrLessEquals(logout.bottom, epsilon: 0.5));
    expect(cancel.right, lessThanOrEqualTo(logout.left));

    // Equal halves, so neither action dominates the other.
    expect(cancel.width, moreOrLessEquals(logout.width, epsilon: 0.5));
    expect(cancel.width, greaterThan(0));
  });

  testWidgets('the buttons stay inside the dialog', (tester) async {
    await openDialog(tester);

    final dialog = tester.getRect(find.byType(AlertDialog));
    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final logout = tester.getRect(find.widgetWithText(FilledButton, 'Log out'));

    expect(cancel.left, greaterThanOrEqualTo(dialog.left));
    expect(logout.right, lessThanOrEqualTo(dialog.right));
    // No RenderFlex overflow was reported while laying any of this out.
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel closes without signing out', (tester) async {
    var signedOut = false;
    await openDialog(tester, onConfirm: () async => signedOut = true);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(signedOut, isFalse);
  });

  testWidgets('Log out shows a spinner until the sign-out finishes', (
    tester,
  ) async {
    // A teardown the test controls, standing in for the two network calls a
    // real sign-out makes.
    final teardown = Completer<void>();
    await openDialog(tester, onConfirm: () => teardown.future);

    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pump();

    // Mid-flight: the dialog stays up, the button is a spinner, and the copy
    // says what's happening. This is the whole point — the old version left the
    // user on an unchanged Profile screen with no feedback at all.
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.text('Signing you out of this device…'), findsOneWidget);

    // Neither action can be used while it runs, and back is blocked too.
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
          .onPressed,
      isNull,
    );

    teardown.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('closes even if the sign-out throws', (tester) async {
    await openDialog(tester, onConfirm: () async => throw StateError('boom'));

    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();

    // The local session is gone by then regardless; stranding the dialog over
    // the login screen would be the worse failure. The error is logged, not
    // rethrown — a tap handler has nowhere to throw to.
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second tap cannot start two sign-outs', (tester) async {
    var calls = 0;
    final teardown = Completer<void>();
    await openDialog(
      tester,
      onConfirm: () {
        calls++;
        return teardown.future;
      },
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pump();

    expect(calls, 1);

    teardown.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('regression: two loose actions still stack', (tester) async {
    // Documents *why* the Row is there. If this ever passes as "side by side",
    // the theme's infinite minimum width has been fixed and the Row can go.
    await pumpThemed(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Log out?'),
              actions: [
                TextButton(onPressed: () {}, child: const Text('Cancel')),
                FilledButton(onPressed: () {}, child: const Text('Log out')),
              ],
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final logout = tester.getRect(find.widgetWithText(FilledButton, 'Log out'));

    expect(cancel.top, lessThan(logout.top));
  });
}
