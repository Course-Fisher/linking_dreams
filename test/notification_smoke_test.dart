// Headless smoke test for the notifications screen and its filter sheet.
//
// Swaps the network/SSE/FCM services for fakes via the service locator, then
// builds the screen and asserts it renders — and, critically, that opening the
// filter sheet lays out without a RenderFlex overflow. That's the class of bug
// static analysis can't see: the sheet's chips are in a `Wrap`, which hands its
// children no height, and it's hosted inside `CustomBottomSheet`'s own
// `SingleChildScrollView`.
//
// Uses timed pumps rather than pumpAndSettle because the shimmer skeleton and
// chip animations never settle.
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/notification/index.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Map<String, dynamic> _notificationJson({
  required int id,
  required String type,
  required String message,
  required DateTime createdAt,
  bool isRead = false,
  int? relatedId,
}) => {
  'id': id,
  'type': type,
  'relatedId': relatedId,
  'message': message,
  'imageUrl': null,
  'isRead': isRead,
  'createdAt': createdAt.toUtc().toIso8601String(),
};

class _FakeNotificationService implements NotificationService {
  NotificationQuery? lastQuery;

  @override
  Future<Result<NotificationPage>> fetchNotifications({
    required NotificationQuery query,
    int page = 1,
    int limit = 20,
  }) async {
    lastQuery = query;
    final now = DateTime.now();
    return Result.success(
      NotificationPage.fromJson({
        'data': [
          _notificationJson(
            id: 1,
            type: 'certificate_issued',
            message: 'You earned a certificate for Flutter Basics',
            createdAt: now.subtract(const Duration(minutes: 5)),
            relatedId: 42,
          ),
          _notificationJson(
            id: 2,
            type: 'transaction_completed',
            message: 'Your payment for Docker Deep Dive went through',
            createdAt: now.subtract(const Duration(hours: 2)),
            isRead: true,
            relatedId: 7,
          ),
          _notificationJson(
            id: 3,
            type: 'announcement',
            message: 'New announcement in Node.js Course',
            createdAt: now.subtract(const Duration(days: 3)),
          ),
        ],
        'meta': {'page': 1, 'limit': 20, 'hasNextPage': false},
      }),
    );
  }

  @override
  Future<Result<NotificationFilters>> fetchFilters() async => Result.success(
    NotificationFilters.fromJson({
      'categories': ['commerce', 'content', 'account'],
      'types': ['enrollment', 'announcement', 'certificate_issued'],
    }),
  );

  @override
  Future<Result<int>> fetchUnreadCount() async => const Result.success(2);

  @override
  Future<Result<NotificationModel>> fetchNotification(int id) async =>
      Result.success(
        NotificationModel.fromJson(
          _notificationJson(
            id: id,
            type: 'welcome',
            message: 'Welcome',
            createdAt: DateTime.now(),
          ),
        ),
      );

  @override
  Future<Result<NotificationModel>> markAsRead(int id) async => Result.success(
    NotificationModel.fromJson(
      _notificationJson(
        id: id,
        type: 'welcome',
        message: 'Welcome',
        createdAt: DateTime.now(),
        isRead: true,
      ),
    ),
  );

  @override
  Future<Result<void>> markAllAsRead() async => const Result.success(null);

  @override
  Future<Result<NotificationPreferences>> fetchPreferences() async =>
      const Result.success(NotificationPreferences());

  @override
  Future<Result<NotificationPreferences>> updatePreferences(
    NotificationPreferencesPatch patch,
  ) async => const Result.success(NotificationPreferences());

  @override
  Future<Result<void>> registerDeviceToken({
    required String token,
    required DevicePlatform platform,
  }) async => const Result.success(null);

  @override
  Future<Result<void>> unregisterDeviceToken(String token) async =>
      const Result.success(null);
}

class _FakeAuthService implements AuthService {
  static const user = AuthUser(
    id: 'u1',
    email: 'asha@example.com',
    name: 'Asha Sharma',
  );

  @override
  Future<Result<AuthUser>> currentUser() async => const Result.success(user);

  // A signed-in fake needs a stored token: `AuthCubit` treats the token as the
  // precondition for `get-session` and resolves to signed-out without one,
  // exactly as it does on a device.
  @override
  Future<String?> readToken() async => 'test-session-token';

  @override
  Future<Result<void>> signOut() async => const Result.success(null);

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeStreamService implements NotificationStreamService {
  @override
  Stream<NotificationModel> get onNotification =>
      const Stream<NotificationModel>.empty();

  @override
  Stream<void> get onResubscribe => const Stream<void>.empty();

  @override
  bool get isConnected => false;

  @override
  void connect() {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {}
}

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Widget _host(Widget child) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        name: AppRoutes.notifications,
        builder: (context, state) => child,
      ),
      GoRoute(
        path: '/notification-settings',
        name: AppRoutes.notificationSettings,
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
    ],
  );
  return ScreenUtilInit(
    designSize: const Size(375, 812),
    builder: (context, _) =>
        MaterialApp.router(theme: lightTheme(context), routerConfig: router),
  );
}

Future<void> _pumpScreen(WidgetTester tester) async {
  await tester.pumpWidget(
    _host(
      BlocProvider<NotificationCubit>.value(
        value: locator<NotificationCubit>()..ensureLoaded(),
        child: const NotificationsScreen(),
      ),
    ),
  );
  await tester.pump(); // kick off ensureLoaded()
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  late _FakeNotificationService service;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // setupLocator() fires AuthCubit.bootstrap(), which reads the token from
    // flutter_secure_storage — stub its channel so the read returns null.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
    AppConfig.init();
    await setupLocator();

    service = _FakeNotificationService();
    locator
      ..unregister<AuthService>()
      ..registerLazySingleton<AuthService>(_FakeAuthService.new)
      ..unregister<AuthUserCache>()
      ..registerLazySingleton<AuthUserCache>(InMemoryAuthUserCache.new)
      ..unregister<AuthCubit>()
      ..registerLazySingleton<AuthCubit>(
        () => AuthCubit(locator<AuthService>(), locator<AuthUserCache>()),
      )
      ..unregister<NotificationService>()
      ..registerLazySingleton<NotificationService>(() => service)
      ..unregister<NotificationStreamService>()
      ..registerLazySingleton<NotificationStreamService>(_FakeStreamService.new)
      // The real FirebasePushService would try to reach the platform channels.
      ..unregister<PushService>()
      ..registerLazySingleton<PushService>(NoopPushService.new)
      ..unregister<NotificationCubit>()
      ..registerLazySingleton<NotificationCubit>(
        () => NotificationCubit(
          locator<NotificationService>(),
          locator<NotificationStreamService>(),
          locator<PushService>(),
          locator<AuthCubit>(),
        ),
      );
  });

  setUp(
    () => locator<AuthCubit>().onAuthenticated(
      const AuthUser(id: 'u1', name: 'Asha Sharma', email: 'asha@example.com'),
    ),
  );

  tearDown(() => locator<NotificationCubit>().reset());

  testWidgets('Notifications list renders rows grouped by date', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    await _pumpScreen(tester);

    expect(find.text('Notifications'), findsOneWidget);
    expect(
      find.text('You earned a certificate for Flutter Basics'),
      findsOneWidget,
    );
    // Date-group bands: two of the three rows are today / older.
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('THIS WEEK'), findsOneWidget);
    // Unread summary + the mark-all action, which only shows while unread.
    expect(find.text('2 unread notifications'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Read-state segmented control filters the list', (tester) async {
    _usePhoneViewport(tester);
    await _pumpScreen(tester);

    await tester.tap(find.text('Unread'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(service.lastQuery?.isRead, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Filter sheet opens and lays out without overflow', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    await _pumpScreen(tester);

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Sheet chrome + both sections from the fake `/filters` response. Scoped to
    // the sheet: a label like "Certificate issued" is legitimately also on the
    // notification row behind it, so an unscoped finder matches twice.
    Finder inSheet(String text) => find.descendant(
      of: find.byType(NotificationFilterSheet),
      matching: find.text(text),
    );

    expect(find.text('Filters'), findsOneWidget);
    expect(inSheet('Category'), findsOneWidget);
    expect(inSheet('Type'), findsOneWidget);
    expect(inSheet('Commerce'), findsOneWidget);
    expect(inSheet('Certificate issued'), findsOneWidget);
    expect(inSheet('Clear all'), findsOneWidget);
    expect(inSheet('Show results'), findsOneWidget);
    // A RenderFlex overflow surfaces here — this is the assertion that would
    // have caught the original wrap-of-unsized-pills layout.
    expect(tester.takeException(), isNull);
  });

  testWidgets('Applying a category from the sheet shows a removable chip', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    await _pumpScreen(tester);

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Commerce'));
    await tester.pump();
    await tester.tap(find.text('Show results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(service.lastQuery?.category, NotificationCategory.commerce);
    // The applied filter comes back as a chip on the screen.
    expect(find.text('Commerce'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
