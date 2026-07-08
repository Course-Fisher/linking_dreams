import 'auth_user.dart';

/// A resolved authentication session: the bearer [token] plus the [user] it
/// belongs to.
///
/// Better Auth returns the token both in the `set-auth-token` response header
/// (captured by `ApiInterceptor`) and in the response body. We read the body
/// copy here so the session is fully described by a single value object.
class AuthSession {
  const AuthSession({required this.token, required this.user});

  final String? token;
  final AuthUser user;

  /// Parses a sign-in / sign-up response: `{ "token": "...", "user": {...} }`.
  /// Some Better Auth flows nest the user; we accept both `user` and a
  /// top-level user object as a fallback.
  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final userJson =
        (json['user'] as Map<String, dynamic>?) ??
        (json['data'] as Map<String, dynamic>?)?['user'] as Map<String, dynamic>?;

    return AuthSession(
      token: json['token'] as String?,
      user: AuthUser.fromJson(userJson ?? json),
    );
  }
}
