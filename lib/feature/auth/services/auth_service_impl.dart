import '../../../core/index.dart';
import '../models/index.dart';
import 'auth_service.dart';
import 'google_sign_in_service.dart';

class AuthServiceImpl implements AuthService {
  const AuthServiceImpl(this._api, this._tokens, this._google);

  final ApiClient _api;
  final TokenStorage _tokens;
  final GoogleSignInService _google;

  @override
  Future<Result<AuthSession>> signUp(SignUpRequest request) {
    // Sign-up returns NO session (`token: null`) and emails a verification OTP —
    // email verification is mandatory. `_authenticate` no-ops the token write for
    // a null token; the app then routes to the OTP screen, and verify-email is
    // what actually signs the user in.
    return _authenticate(ApiEndpoints.signUpEmail, request.toJson());
  }

  @override
  Future<Result<AuthSession>> signIn(SignInRequest request) {
    return _authenticate(ApiEndpoints.signInEmail, request.toJson());
  }

  @override
  Future<Result<AuthSession>> signInWithGoogle() async {
    try {
      // Step 1 — the native picker mints an ID token for the backend's audience.
      final idToken = await _google.signIn();
      if (idToken == null) {
        return const Result.failure(
          CancelledFailure('Google sign-in was cancelled.'),
        );
      }

      // Step 2 — exchange it for a real session. `SocialSignInRequest` nests the
      // token the way Better Auth wants: `idToken: { token: ... }`.
      return _authenticate(
        ApiEndpoints.signInSocial,
        SocialSignInRequest(provider: 'google', idToken: idToken).toJson(),
      );
    } catch (e) {
      // The SDK throws for cancel-adjacent and misconfiguration cases; the
      // mapper turns those into a readable Failure so no session escapes here.
      return Result.failure(mapErrorToFailure(e));
    }
  }



  /// Shared sign-in/up path: POST credentials, parse the session, and persist
  /// the body token as a belt-and-braces backup to the interceptor's header
  /// capture (some flows only return it in one place).
  Future<Result<AuthSession>> _authenticate(
    String path,
    Map<String, dynamic> body,
  ) async {
    final result = await _api.post<AuthSession>(
      path,
      data: body,
      parser: (json) => AuthSession.fromJson(json as Map<String, dynamic>),
    );

    if (result case Success(:final data)) {
      if (data.token != null && data.token!.isNotEmpty) {
        await _tokens.write(data.token!);
        AppLogger.i('Persisted token from $path body', name: 'AUTH');
      } else {
        // Not necessarily a problem — sign-up legitimately returns no session,
        // and some flows only send the token in the `set-auth-token` header
        // (captured by ApiInterceptor). But if this logs on sign-IN, the header
        // capture is the only thing standing between us and a lost session.
        AppLogger.i('No token in $path body', name: 'AUTH');
      }
    }
    return result;
  }

  @override
  Future<Result<AuthUser>> currentUser() {
    // Better Auth returns `{ session, user }` (or null when signed out).
    return _api.get<AuthUser>(
      ApiEndpoints.getSession,
      parser: (json) {
        if (json is! Map<String, dynamic> || json['user'] == null) {
          throw const PreconditionException('No active session.');
        }
        return AuthUser.fromJson(json['user'] as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Result<void>> signOut() async {
    // Best-effort server revoke; all local storage is wiped regardless so the
    // user is fully signed out even if the network call fails.
    final result = await _api.post<void>(
      ApiEndpoints.signOut,
      parser: (_) {},
    );
    // Drop the native Google session too, or the next tap silently re-uses the
    // same account instead of showing the picker.
    await _google.signOut();
    await _tokens.clearAll();
    return result;
  }

  @override
  Future<Result<void>> forgetPassword(ForgetPasswordRequest request) {
    return _api.post<void>(
      ApiEndpoints.forgetPassword,
      data: request.toJson(),
      parser: (_) {},
    );
  }

  @override
  Future<Result<void>> requestPasswordResetOtp(
    RequestPasswordResetOtpRequest request,
  ) {
    return _api.post<void>(
      ApiEndpoints.emailOtpRequestPasswordReset,
      data: request.toJson(),
      parser: (_) {},
    );
  }

  @override
  Future<Result<void>> resetPasswordWithOtp(ResetPasswordOtpRequest request) {
    return _api.post<void>(
      ApiEndpoints.emailOtpResetPassword,
      data: request.toJson(),
      parser: (_) {},
    );
  }

  @override
  Future<Result<void>> sendVerificationOtp(SendVerificationOtpRequest request) {
    return _api.post<void>(
      ApiEndpoints.emailOtpSendVerification,
      data: request.toJson(),
      parser: (_) {},
    );
  }

  @override
  Future<Result<AuthSession>> verifyEmailOtp(VerifyEmailOtpRequest request) {
    // verify-email returns `{ status, token, user }` — parse + persist the token
    // exactly like a sign-in so the user is signed in on success.
    return _authenticate(ApiEndpoints.emailOtpVerifyEmail, request.toJson());
  }

  @override
  Future<Result<void>> sendVerificationEmail(String email) {
    return _api.post<void>(
      ApiEndpoints.sendVerificationEmail,
      data: {'email': email},
      parser: (_) {},
    );
  }

  @override
  Future<String?> readToken() => _tokens.read();
}
