import '../../../core/index.dart';
import '../models/index.dart';
import 'auth_service.dart';

class AuthServiceImpl implements AuthService {
  const AuthServiceImpl(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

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
  Future<Result<AuthSession>> signInSocial(SocialSignInRequest request) {
    return _authenticate(ApiEndpoints.signInSocial, request.toJson());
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

    if (result case Success(:final data) when data.token != null) {
      await _tokens.write(data.token!);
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
