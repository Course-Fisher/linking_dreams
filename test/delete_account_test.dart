// Account deletion is a store-compliance surface before it is a feature, and
// the compliance lives in details that are easy to "tidy" away later:
//
//   * Apple 5.1.1(v) wants the option initiated IN the app and, when the flow
//     finishes on the web, a link "directly to the page where they can complete
//     the process" — so the constant must stay the deep page, never the
//     dashboard root.
//   * Google wants that same page reachable from a browser without the app.
//   * Neither accepts a logout. Wiping local storage leaves the account intact.
//
// The URL is therefore pinned here rather than trusted to review: a well-meant
// change to `dashboard.coursefisher.com` would still build, still open a real
// page, and still fail App Review.
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/core/constants/app_constants.dart';
import 'package:course_fisher/core/utils/delete_account.dart';

void main() {
  // 375x812 @1x, so ScreenUtil's design size maps 1:1. At the 800x600 default
  // it scales every `.sp` by 800/375 and the dialog's own text overflows it —
  // a harness artefact that looks exactly like a layout bug.
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(375, 812);
    view.devicePixelRatio = 1.0;
  });

  tearDown(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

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

  Future<void> openDialog(WidgetTester tester) async {
    await pumpThemed(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => openDeleteAccount(context),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('deleteAccountUrl', () {
    test('points at the deletion page itself, not the dashboard root', () {
      final uri = Uri.parse(AppConstants.deleteAccountUrl);

      // A root link is the specific thing Apple rejects — the reviewer must
      // land on the deletion form, not be asked to find it.
      expect(uri.path, '/delete-account');
      expect(uri.pathSegments, isNotEmpty);
      expect(uri.host, 'dashboard.coursefisher.com');
    });

    test('is https, so the page opens without an ATS exemption', () {
      expect(Uri.parse(AppConstants.deleteAccountUrl).scheme, 'https');
    });

    test('is a different destination from instructor signup', () {
      // Both live on the dashboard; a copy-paste that pointed deletion at
      // /signup would send a reviewer to a sign-up form.
      expect(
        AppConstants.deleteAccountUrl,
        isNot(AppConstants.instructorSignupUrl),
      );
    });
  });

  // The real app runs under go_router with a NESTED navigator: Profile lives
  // inside the tab shell, so its context resolves to the shell's Navigator
  // while `showDialog` pushes onto the ROOT one (useRootNavigator defaults to
  // true). That gap is the whole bug — the button callbacks closed over the
  // context passed into `openDeleteAccount`, so popping it took a page off the
  // shell instead of closing the dialog:
  //   "You have popped the last page off of the stack, there are no pages left
  //    to show", then a `!_debugLocked` assertion as the tree unwound.
  //
  // A single flat route does NOT reproduce it — both contexts resolve to the
  // same Navigator and the buggy code passes. The ShellRoute below is load
  // bearing; verified by reintroducing the bug and watching these fail.
  Future<void> pumpRouted(WidgetTester tester) async {
    final shellKey = GlobalKey<NavigatorState>();
    final router = GoRouter(
      routes: [
        ShellRoute(
          navigatorKey: shellKey,
          builder: (context, state, child) => Scaffold(body: child),
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => Builder(
                builder: (inner) => Column(
                  children: [
                    const Text('HOST'),
                    TextButton(
                      onPressed: () => openDeleteAccount(inner),
                      child: const Text('open'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (context, _) => MaterialApp.router(
          theme: lightTheme(context),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('under a nested go_router navigator', () {
    testWidgets('Cancel closes the dialog, not the page beneath it', (
      tester,
    ) async {
      await pumpRouted(tester);
      expect(find.text('Delete your account?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Delete your account?'), findsNothing);
      expect(find.text('HOST'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Continue closes the dialog, not the page beneath it', (
      tester,
    ) async {
      await pumpRouted(tester);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Delete your account?'), findsNothing);
      expect(find.text('HOST'), findsOneWidget);
      // url_launcher has no platform implementation under test; openExternalUrl
      // swallows that and returns false, so the only visible effect is the
      // fallback snackbar. What matters here is that nothing was popped.
      expect(tester.takeException(), isNull);
    });

    testWidgets('a barrier tap is treated as cancel', (tester) async {
      await pumpRouted(tester);

      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();

      expect(find.text('Delete your account?'), findsNothing);
      expect(find.text('HOST'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('confirmation dialog', () {
    testWidgets('warns that deletion is permanent before leaving the app', (
      tester,
    ) async {
      await openDialog(tester);

      expect(find.text('Delete your account?'), findsOneWidget);
      // The two facts a user needs before a one-way door: what goes, and that
      // it does not come back.
      expect(find.textContaining('permanently'), findsOneWidget);
      expect(find.textContaining('cannot be undone'), findsOneWidget);
    });

    testWidgets('says the flow finishes on the web', (tester) async {
      await openDialog(tester);

      // An unexplained jump to a browser page titled "Delete my account" is
      // alarming; saying so up front is what stops it reading as a bug.
      expect(find.textContaining('website'), findsOneWidget);
    });

    testWidgets('offers a way out', (tester) async {
      await openDialog(tester);

      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
    });

    testWidgets('Cancel closes without navigating away', (tester) async {
      await openDialog(tester);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Delete your account?'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
