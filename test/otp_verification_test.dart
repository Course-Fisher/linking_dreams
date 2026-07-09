// Tests for the OTP + reset-password flows.
//
//  * Sign-up OTP: the 6-box input renders, a complete code verifies via
//    verify-email → get-session and signs the user in.
//  * Password reset: the OTP screen hands the code to the reset-password screen,
//    which sets the password (sign-in-after-reset) and surfaces bad-code errors.
//
// Swaps AuthService for a fake via the service locator so nothing hits the network.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/config/index.dart';
import 'package:linking_dreams/core/index.dart';
import 'package:linking_dreams/feature/auth/index.dart';

/// Records calls and returns canned results.
class _FakeAuthService implements AuthService {
  int sendVerificationCalls = 0;
  int requestResetCalls = 0;
  String? lastVerifiedOtp;
  String? lastResetOtp;
  String? lastResetPassword;
  bool verifyShouldSucceed = true;
  Failure? resetFailure; // null → reset succeeds
  Failure? signInFailure; // null → sign-in succeeds

  @override
  Future<Result<void>> sendVerificationOtp(SendVerificationOtpRequest request) async {
    sendVerificationCalls++;
    return const Result.success(null);
  }

  @override
  Future<Result<AuthSession>> verifyEmailOtp(VerifyEmailOtpRequest request) async {
    lastVerifiedOtp = request.otp;
    return verifyShouldSucceed
        ? Result.success(
            AuthSession(
              token: 'tok_123',
              user: AuthUser(
                id: 'u1',
                email: request.email,
                name: 'Asha',
                emailVerified: true,
              ),
            ),
          )
        : const Result.failure(
            ServerFailure(
              statusCode: 400,
              message: 'Invalid OTP',
              code: 'INVALID_OTP',
            ),
          );
  }

  @override
  Future<Result<void>> requestPasswordResetOtp(
    RequestPasswordResetOtpRequest request,
  ) async {
    requestResetCalls++;
    return const Result.success(null);
  }

  @override
  Future<Result<void>> resetPasswordWithOtp(ResetPasswordOtpRequest request) async {
    lastResetOtp = request.otp;
    lastResetPassword = request.password;
    final failure = resetFailure;
    return failure == null
        ? const Result.success(null)
        : Result.failure(failure);
  }

  @override
  Future<Result<AuthUser>> currentUser() async => const Result.success(
    AuthUser(id: 'u1', email: 'student@example.com', name: 'Asha'),
  );

  @override
  Future<Result<AuthSession>> signIn(SignInRequest request) async {
    final failure = signInFailure;
    if (failure != null) return Result.failure(failure);
    return Result.success(
      AuthSession(
        token: 'tok_123',
        user: AuthUser(id: 'u1', email: request.email, name: 'Asha'),
      ),
    );
  }

  // ── Unused by these tests ────────────────────────────────────────────────
  @override
  Future<Result<AuthSession>> signUp(SignUpRequest request) =>
      throw UnimplementedError();
  @override
  Future<Result<AuthSession>> signInSocial(SocialSignInRequest request) =>
      throw UnimplementedError();
  @override
  Future<Result<void>> signOut() async => const Result.success(null);
  @override
  Future<Result<void>> forgetPassword(ForgetPasswordRequest request) =>
      throw UnimplementedError();
  @override
  Future<Result<void>> sendVerificationEmail(String email) =>
      throw UnimplementedError();
  @override
  Future<String?> readToken() async => null;
}

late _FakeAuthService _fakeAuth;

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Hosts a single screen under ScreenUtilInit + MaterialApp.
Widget _host(Widget child) => ScreenUtilInit(
  designSize: const Size(375, 812),
  builder: (context, _) =>
      MaterialApp(theme: lightTheme(context), home: child),
);

/// Hosts the OTP → reset flow under a minimal GoRouter (no redirect guard).
GoRouter _flowRouter() => GoRouter(
  initialLocation: '/seed',
  routes: [
    GoRoute(path: '/seed', builder: (c, s) => const Scaffold(body: SizedBox())),
    GoRoute(
      path: AppRoutes.otpVerificationPath,
      name: AppRoutes.otpVerification,
      builder: (c, s) =>
          OtpVerificationScreen(args: s.extra as OtpVerificationArgs),
    ),
    GoRoute(
      path: AppRoutes.resetPasswordPath,
      name: AppRoutes.resetPassword,
      builder: (c, s) => ResetPasswordScreen(args: s.extra as ResetPasswordArgs),
    ),
  ],
);

void _resetSession() => locator<AuthCubit>().continueAsGuest();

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
    _fakeAuth = _FakeAuthService();
    locator
      ..unregister<AuthService>()
      ..registerLazySingleton<AuthService>(() => _fakeAuth);
  });

  setUp(() {
    _fakeAuth
      ..sendVerificationCalls = 0
      ..requestResetCalls = 0
      ..lastVerifiedOtp = null
      ..lastResetOtp = null
      ..lastResetPassword = null
      ..verifyShouldSucceed = true
      ..resetFailure = null
      ..signInFailure = null;
    _resetSession();
  });

  const signupArgs = OtpVerificationArgs(
    email: 'student@example.com',
    purpose: OtpPurpose.signup,
  );
  const resetOtpArgs = OtpVerificationArgs(
    email: 'student@example.com',
    purpose: OtpPurpose.passwordReset,
  );
  const resetArgs = ResetPasswordArgs(
    email: 'student@example.com',
    otp: '483920',
  );

  testWidgets('signup OTP: sends a code on open and renders', (tester) async {
    _usePhoneViewport(tester);
    await tester.pumpWidget(_host(const OtpVerificationScreen(args: signupArgs)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Verify your email'), findsOneWidget);
    expect(find.textContaining('student@example.com'), findsOneWidget);
    expect(find.text('Verify'), findsOneWidget);
    expect(_fakeAuth.sendVerificationCalls, 1);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox()); // cancel cooldown timer
  });

  testWidgets('signup OTP: full code verifies and signs the user in', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    await tester.pumpWidget(_host(const OtpVerificationScreen(args: signupArgs)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    expect(_fakeAuth.lastVerifiedOtp, '123456');
    expect(locator<AuthCubit>().state.isAuthenticated, isTrue);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reset OTP: Continue carries the code to the reset screen', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final router = _flowRouter();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (context, _) =>
            MaterialApp.router(theme: lightTheme(context), routerConfig: router),
      ),
    );
    router.goNamed(AppRoutes.otpVerification, extra: resetOtpArgs);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Reset flow sends via request-password-reset and shows "Continue".
    expect(_fakeAuth.requestResetCalls, 1);
    expect(find.text('Continue'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '483920');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Set a new password'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reset screen: sets password and signs the user in', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    await tester.pumpWidget(_host(const ResetPasswordScreen(args: resetArgs)));
    await tester.pump();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'newPassword123');
    await tester.enterText(fields.at(1), 'newPassword123');
    await tester.tap(find.text('Reset password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(_fakeAuth.lastResetOtp, '483920');
    expect(_fakeAuth.lastResetPassword, 'newPassword123');
    expect(locator<AuthCubit>().state.isAuthenticated, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset screen: an invalid code shows a friendly message', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _fakeAuth.resetFailure = const ServerFailure(
      statusCode: 400,
      message: 'Invalid OTP',
      code: 'INVALID_OTP',
    );

    // Hosted under a router because the error path calls context.canPop().
    final router = _flowRouter();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (context, _) =>
            MaterialApp.router(theme: lightTheme(context), routerConfig: router),
      ),
    );
    router.goNamed(AppRoutes.resetPassword, extra: resetArgs);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'newPassword123');
    await tester.enterText(fields.at(1), 'newPassword123');
    await tester.tap(find.text('Reset password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Incorrect code. Please try again.'), findsOneWidget);
    expect(locator<AuthCubit>().state.isAuthenticated, isFalse);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 2)); // let showSnackBarThen settle
  });

  test('OtpVerificationCubit blocks resend during cooldown', () async {
    final cubit = locator<OtpVerificationCubit>(param1: resetOtpArgs);
    await cubit.sendInitialCode();
    expect(_fakeAuth.requestResetCalls, 1);
    expect(cubit.state.resendSeconds, OtpVerificationCubit.resendCooldown);

    await cubit.resend(); // cooldown active → no-op
    expect(_fakeAuth.requestResetCalls, 1);

    await cubit.close();
  });

  test('LoginCubit flags an unverified email so the view can route to OTP', () async {
    _fakeAuth.signInFailure = const ServerFailure(
      statusCode: 403,
      message: 'Email not verified',
      code: 'EMAIL_NOT_VERIFIED',
    );
    final cubit = locator<LoginCubit>();
    await cubit.signInWithEmail(
      email: 'student@example.com',
      password: 'password123',
    );

    expect(cubit.state.status.isFailure, isTrue);
    expect(cubit.state.emailNeedsVerification, isTrue);
    expect(locator<AuthCubit>().state.isAuthenticated, isFalse);

    await cubit.close();
  });

  test('AuthCubit.signOut returns to the unauthenticated state', () async {
    final auth = locator<AuthCubit>();
    auth.onAuthenticated(
      const AuthUser(id: 'u1', email: 'student@example.com', name: 'Asha'),
    );
    expect(auth.state.isAuthenticated, isTrue);

    await auth.signOut();

    expect(auth.state.isAuthenticated, isFalse);
  });

  test('InMemoryTokenStorage.clearAll wipes the token', () async {
    final storage = InMemoryTokenStorage();
    await storage.write('tok_abc');
    expect(await storage.read(), 'tok_abc');
    await storage.clearAll();
    expect(await storage.read(), isNull);
  });

  test('otpRejectionMessage maps the documented error codes', () {
    expect(
      otpRejectionMessage(
        const ServerFailure(statusCode: 400, message: 'x', code: 'OTP_EXPIRED'),
      ),
      'Code expired. Request a new one.',
    );
    expect(
      otpRejectionMessage(
        const ServerFailure(
          statusCode: 400,
          message: 'x',
          code: 'TOO_MANY_ATTEMPTS',
        ),
      ),
      'Too many attempts. Request a new code.',
    );
    expect(otpRejectionMessage(const NetworkFailure()), isNull);
  });
}
