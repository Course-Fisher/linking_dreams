import '../../../core/index.dart';
import '../models/index.dart';
import 'auth_service.dart';

class AuthServiceImpl implements AuthService {
  const AuthServiceImpl(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

  @override
  Future<Result<AuthSession>> signUp(SignUpRequest request) {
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
    // Best-effort server revoke; the local token is cleared regardless so the
    // user is signed out even if the network call fails.
    final result = await _api.post<void>(
      ApiEndpoints.signOut,
      parser: (_) {},
    );
    await _tokens.clear();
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
