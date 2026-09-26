import '../../../core/index.dart';
import '../models/index.dart';
import 'apple_sign_in_service.dart';
import 'auth_service.dart';
import 'google_sign_in_service.dart';

class AuthServiceImpl implements AuthService {
  const AuthServiceImpl(this._api, this._tokens, this._google, this._apple);

  final ApiClient _api;
  final TokenStorage _tokens;
  final GoogleSignInService _google;
  final AppleSignInService _apple;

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
      return await _authenticate(
        ApiEndpoints.signInSocial,
        SocialSignInRequest(provider: 'google', idToken: idToken).toJson(),
      );
    } catch (e) {
      // The SDK throws for cancel-adjacent and misconfiguration cases; the
      // mapper turns those into a readable Failure so no session escapes here.
      return Result.failure(mapErrorToFailure(e));
    }
  }

  @override
  Future<Result<AuthSession>> signInWithApple() async {
    try {
      // Step 1 — the native sheet mints an identity token for our bundle id.
      final idToken = await _apple.signIn();
      if (idToken == null) {
        return const Result.failure(
          CancelledFailure('Apple sign-in was cancelled.'),
        );
      }

      // Step 2 — exchange it for a real session. Same nesting as Google:
      // Better Auth reads `idToken: { token: ... }`, and a bare string is
      // silently treated as *no* credential (it answers with a redirect
      // payload, which `AuthSession.fromJson` rejects rather than faking).
      return await _authenticate(
        ApiEndpoints.signInSocial,
        SocialSignInRequest(provider: 'apple', idToken: idToken).toJson(),
      );
    } catch (e) {
      // The SDK throws for unavailable-device and missing-capability cases; the
      // mapper turns those into a readable Failure so no session escapes here.
      return Result.failure(mapErrorToFailure(e));
    }
  }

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

  static const Duration _revokeTimeout = Duration(seconds: 5);

  @override
  Future<Result<void>> signOut() async {
    // Best-effort server revoke; all local storage is wiped regardless so the
    // user is fully signed out even if the network call fails. The request is
    // NOT cancelled on timeout — it may still land and revoke the session; we
    // just stop waiting for it.
    final result = await _api
        .post<void>(ApiEndpoints.signOut, parser: (_) {})
        .timeout(
          _revokeTimeout,
          onTimeout: () {
            AppLogger.i(
              'sign-out revoke timed out after ${_revokeTimeout.inSeconds}s — '
              'continuing with the local wipe',
              name: 'AUTH',
            );
            return const Result.failure(
              Failure.timeout('The sign-out request timed out.'),
            );
          },
        );
    // Drop the native Google session too, or the next tap silently re-uses the
    // same account instead of showing the picker. Bounded for the same reason:
    // it swallows its own errors but not a hung platform channel.
    await _google.signOut().timeout(_revokeTimeout, onTimeout: () {});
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
  Future<Result<PasswordChangeOutcome>> changePassword(
    ChangePasswordRequest request,
  ) async {
    final tokenBefore = await _tokens.read();
    final result = await _api.post<String?>(
      ApiEndpoints.changePassword,
      data: request.toJson(),
      parser: (json) =>
          json is Map<String, dynamic> ? json['token'] as String? : null,
    );

    if (result case ResultFailure(:final failure)) {
      return Result.failure(failure);
    }
    final tokenAfter = await _tokens.read();
    if (tokenAfter != tokenBefore) {
      AppLogger.i(
        'change-password: session rotated via set-auth-token header',
        name: 'AUTH',
      );
      return const Result.success(PasswordChangeOutcome.sessionKept);
    }

    final bodyToken = result.dataOrNull;
    if (bodyToken != null && bodyToken.isNotEmpty) {
      await _tokens.write(bodyToken);
      AppLogger.i('change-password: session rotated via body', name: 'AUTH');
      return const Result.success(PasswordChangeOutcome.sessionKept);
    }

    if (!request.revokeOtherSessions) {
      // Nothing was revoked, so the token we arrived with is still the session.
      return const Result.success(PasswordChangeOutcome.sessionKept);
    }
    AppLogger.i(
      'change-password: no replacement token — probing get-session',
      name: 'AUTH',
    );
    final probe = await currentUser();
    if (probe case ResultFailure(failure: UnauthorizedFailure())) {
      AppLogger.i(
        'change-password: this session was revoked too',
        name: 'AUTH',
      );
      return const Result.success(PasswordChangeOutcome.sessionEnded);
    }
    return const Result.success(PasswordChangeOutcome.sessionKept);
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
