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
      final credentials = await _google.signIn();
      if (credentials == null) {
        return const Result.failure(
          CancelledFailure('Google sign-in was cancelled.'),
        );
      }

      // Step 2 — exchange it for a real session. `SocialSignInRequest` nests the
      // credentials the way Better Auth wants:
      // `idToken: { token, accessToken? }`.
      return _authenticate(
        ApiEndpoints.signInSocial,
        SocialSignInRequest(
          provider: 'google',
          idToken: credentials.idToken,
          accessToken: credentials.accessToken,
        ).toJson(),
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
  ///
  /// The header capture must WIN over the body copy. Better Auth's bearer
  /// plugin documents `set-auth-token` as *the* client token, and it can be a
  /// signed variant (`token.signature`) of the raw body `token`. The
  /// interceptor persists the header before this method resumes, so writing
  /// the body copy unconditionally would replace the signed token with one the
  /// server may refuse — a session that dies the moment it's minted.
  Future<Result<AuthSession>> _authenticate(
    String path,
    Map<String, dynamic> body,
  ) async {
    final tokenBefore = await _tokens.read();

    final result = await _api.post<AuthSession>(
      path,
      data: body,
      parser: (json) => AuthSession.fromJson(json as Map<String, dynamic>),
    );

    if (result case Success(:final data)) {
      // If the stored token changed across the request, the interceptor
      // captured a `set-auth-token` header from this very response — that copy
      // is authoritative, so leave it alone.
      final tokenAfter = await _tokens.read();
      final headerCaptured = tokenAfter != tokenBefore;

      if (headerCaptured) {
        AppLogger.i(
          'Keeping set-auth-token header token from $path '
          '(body token ${data.token == null ? 'absent' : 'ignored'})',
          name: 'AUTH',
        );
      } else if (data.token != null && data.token!.isNotEmpty) {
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
    // Better Auth returns `{ session, user }` — or **200 with a null body**
    // when the bearer token maps to no session. It does not 401 here, so an
    // empty 200 is the *only* signal that a stored token is dead.
    return _api.get<AuthUser>(
      ApiEndpoints.getSession,
      parser: (json) {
        if (json is! Map<String, dynamic> || json['user'] == null) {
          // Deliberately an UnauthorizedFailure, not a PreconditionException:
          // the latter maps to `Failure.unknown`, which AuthCubit treats as a
          // flaky-network blip and stays signed in — leaving the user in a
          // signed-in shell backed by a token the server has already forgotten,
          // permanently. Thrown Failures pass through `mapErrorToFailure`
          // untouched, so this reaches AuthCubit as the 401-equivalent it is.
          throw const Failure.unauthorized('No active session.');
        }
        return AuthUser.fromJson(json['user'] as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Result<void>> signOut() async {
    // Best-effort server revoke; all local storage is wiped regardless so the
    // user is fully signed out even if the network call fails.
    final result = await _api.post<void>(ApiEndpoints.signOut, parser: (_) {});
    // Drop the native Google session too, or the next tap silently re-uses the
    // same account instead of showing the picker.
    await _google.signOut();
    await _tokens.clearAll();
    return result;
  }

  @override
  Future<void> clearSession() async {
    // No server call: the token is already rejected, so POSTing sign-out with
    // it just fails. Drop the native Google session too, otherwise the next
    // sign-in silently reuses the account whose session just died.
    await _google.signOut();
    await _tokens.clear();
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
