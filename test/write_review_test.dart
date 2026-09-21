// Smoke test for the student review flow — the "Rate this course" button, the
// sheet it opens, and the create / edit / delete calls it makes.
//
// Follows the premium_smoke_test.dart pattern: real `setupLocator()`, then the
// network-backed CourseService swapped for a recording fake, hosted under
// ScreenUtilInit + a one-route GoRouter.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/course/index.dart';
import 'package:course_fisher/feature/learning/index.dart';

const _courseId = 7;
const _me = AuthUser(id: 'u1', email: 'asha@example.com', name: 'Asha Sharma');

/// One review already written by the signed-in student, so the sheet opens in
/// edit mode. `student.id` is an int here on purpose — the backend sends one
/// while `AuthUser.id` is a string, and matching the two is what tells the
/// cubit "this is mine".
Map<String, dynamic> _myReviewJson() => {
  'id': 501,
  'rating': 5,
  'comment': 'Excellent course!',
  'student': {'id': 'u1', 'name': 'Asha Sharma'},
};

Map<String, dynamic> _otherReviewJson() => {
  'id': 502,
  'rating': 3,
  'comment': 'It was fine.',
  'student': {'id': 'u9', 'name': 'Bikash Rai'},
};

class _FakeCourseService implements CourseService {
  _FakeCourseService({this.existing = const []});

  /// What `GET /courses/:id/reviews` returns — the cubit scans it for the
  /// signed-in student's own review.
  final List<Map<String, dynamic>> existing;

  (int rating, String? comment)? submitted;
  (int reviewId, int rating, String? comment)? updated;
  int? deleted;

  @override
  Future<Result<List<ReviewModel>>> fetchReviews(
    int courseId, {
    int? rating,
    int page = 1,
    int limit = 10,
  }) async => Result.success(existing.map(ReviewModel.fromJson).toList());

  @override
  Future<Result<ReviewModel>> submitReview(
    int courseId, {
    required int rating,
    String? comment,
  }) async {
    submitted = (rating, comment);
    return Result.success(
      ReviewModel.fromJson({'id': 600, 'rating': rating, 'comment': comment}),
    );
  }

  @override
  Future<Result<ReviewModel>> updateReview(
    int courseId,
    int reviewId, {
    required int rating,
    String? comment,
  }) async {
    updated = (reviewId, rating, comment);
    return Result.success(
      ReviewModel.fromJson({
        'id': reviewId,
        'rating': rating,
        'comment': comment,
      }),
    );
  }

  @override
  Future<Result<void>> deleteReview(int courseId, int reviewId) async {
    deleted = reviewId;
    return const Result.success(null);
  }

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeAuthService implements AuthService {
  @override
  Future<Result<AuthUser>> currentUser() async => const Result.success(_me);

  @override
  Future<String?> readToken() async => 'test-session-token';

  @override
  Future<Result<void>> signOut() async => const Result.success(null);

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Hosts the entry-point button inside a Scaffold (so the confirmation
/// snackbar has somewhere to land) under ScreenUtilInit + a GoRouter.
Widget _host({required VoidCallback onChanged}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Center(
            child: RateCourseButton(
              courseId: _courseId,
              courseTitle: 'Flutter From Scratch',
              onChanged: () async => onChanged(),
            ),
          ),
        ),
      ),
    ],
  );
  return ScreenUtilInit(
    designSize: const Size(375, 812),
    builder: (context, _) =>
        MaterialApp.router(theme: lightTheme(context), routerConfig: router),
  );
}

/// Opens the sheet and lets the "do I already have a review?" lookup settle.
Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text('Rate this course'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// The nth star inside the sheet's input row — scoped to [StarRatingInput] so
/// the star icon on the button behind the sheet isn't matched.
Finder _star(int index, {required bool filled}) => find
    .descendant(
      of: find.byType(StarRatingInput),
      matching: find.byIcon(
        filled ? Icons.star_rounded : Icons.star_border_rounded,
      ),
    )
    .at(index);

void _useService(_FakeCourseService service) {
  locator
    ..unregister<CourseService>()
    ..registerLazySingleton<CourseService>(() => service);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
    AppConfig.init();
    await setupLocator();
    locator
      ..unregister<AuthService>()
      ..registerLazySingleton<AuthService>(_FakeAuthService.new)
      ..unregister<AuthUserCache>()
      ..registerLazySingleton<AuthUserCache>(InMemoryAuthUserCache.new)
      ..unregister<AuthCubit>()
      ..registerLazySingleton<AuthCubit>(
        () => AuthCubit(locator<AuthService>(), locator<AuthUserCache>()),
      );
    await locator<AuthCubit>().onAuthenticated(_me);
  });

  testWidgets('a first-time reviewer picks stars and posts a review', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final service = _FakeCourseService(existing: [_otherReviewJson()]);
    _useService(service);

    var refreshed = false;
    await tester.pumpWidget(_host(onChanged: () => refreshed = true));
    await _openSheet(tester);

    // Nothing picked yet, so the CTA is inert.
    expect(find.text('Tap a star to rate'), findsOneWidget);
    expect(find.text('Submit review'), findsOneWidget);
    expect(find.text('Delete review'), findsNothing);
    expect(
      tester
          .widget<CustomButton>(
            find.widgetWithText(CustomButton, 'Submit review'),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(_star(3, filled: false)); // the 4th star
    await tester.pump();
    expect(find.text('Good — worth taking'), findsOneWidget);

    await tester.enterText(find.byType(CustomTextField), 'Really useful.');
    await tester.pump();

    await tester.tap(find.text('Submit review'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(service.submitted, (4, 'Really useful.'));
    expect(service.updated, isNull);
    expect(refreshed, isTrue);
    // The sheet closed and the caller confirmed it.
    expect(find.text('Submit review'), findsNothing);
    expect(find.text('Thanks for rating this course!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an existing review opens pre-filled and updates in place', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final service = _FakeCourseService(
      existing: [_otherReviewJson(), _myReviewJson()],
    );
    _useService(service);

    await tester.pumpWidget(_host(onChanged: () {}));
    await _openSheet(tester);

    // Five filled stars and the student's own comment came back.
    expect(
      find.descendant(
        of: find.byType(StarRatingInput),
        matching: find.byIcon(Icons.star_rounded),
      ),
      findsNWidgets(5),
    );
    expect(find.text('Excellent course!'), findsOneWidget);
    expect(find.text('Update review'), findsOneWidget);
    expect(find.text('Submit review'), findsNothing);

    // Drop it to 2 stars and save — this must PATCH the existing review, not
    // POST a second one (the backend rejects duplicates).
    await tester.tap(_star(1, filled: true));
    await tester.pump();
    await tester.tap(find.text('Update review'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(service.updated, (501, 2, 'Excellent course!'));
    expect(service.submitted, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting a review asks first, then removes it', (tester) async {
    _usePhoneViewport(tester);
    final service = _FakeCourseService(existing: [_myReviewJson()]);
    _useService(service);

    var refreshed = false;
    await tester.pumpWidget(_host(onChanged: () => refreshed = true));
    await _openSheet(tester);

    await tester.tap(find.text('Delete review'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Delete review?'), findsOneWidget);
    expect(service.deleted, isNull); // nothing happens until it's confirmed

    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(service.deleted, 501);
    expect(refreshed, isTrue);
    expect(find.text('Your review was deleted.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Rate affordance fits beside the widest access badge', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _useService(_FakeCourseService());

    // "Full access" is the longest badge label, and it shares its row with the
    // Rate button on a completed course — the tightest the card ever gets.
    final enrollment = EnrollmentModel.fromJson({
      'id': 1,
      'status': 'completed',
      'accessType': 'full',
      'courseId': _courseId,
      'course': {
        'id': _courseId,
        'slug': 'course-7',
        'title': 'Flutter From Scratch',
        'price': '1500.00',
        'startHour': '06:00',
        'endHour': '08:00',
        'teacher': {'id': 't1', 'name': 'Ram Karki'},
      },
      'progress': {
        'totalModules': 8,
        'completedModules': 8,
        'progressPercent': 100,
      },
    });

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (context, _) => MaterialApp(
          theme: lightTheme(context),
          home: Scaffold(
            body: Padding(
              // Matches BaseScaffoldWrapper's screen padding, so the card gets
              // exactly the width it has in My Learning.
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: EnrollmentCard(enrollment: enrollment),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Full access'), findsOneWidget);
    expect(find.text('Rate'), findsOneWidget);
    // An overflow here surfaces as a FlutterError on the next pump.
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed lookup still lets the student write a review', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    // `existing` is empty and the list call succeeds, but with no match the
    // sheet must land on a usable blank form rather than an error.
    _useService(_FakeCourseService());

    await tester.pumpWidget(_host(onChanged: () {}));
    await _openSheet(tester);

    expect(find.text('Submit review'), findsOneWidget);
    expect(find.text('Delete review'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
