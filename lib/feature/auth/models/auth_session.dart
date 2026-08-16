import '../../../core/index.dart';
import 'auth_user.dart';

/// What a successful password change did to *this* device's session.
///
/// `change-password` with `revokeOtherSessions` revokes every session the user
/// has, so the caller only stays signed in if the server hands back a
/// replacement token. Which of the two happened decides whether the app can
/// carry on or has to send the user back to the login screen.
enum PasswordChangeOutcome {
  /// The session survived — either it was never revoked, or a fresh token
  /// arrived and was persisted in place of the old one.
  sessionKept,

  /// This device's session was revoked and no replacement token arrived, so the
  /// user must sign in again with their new password.
  sessionEnded,
}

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
    // A social sign-in with no verifiable credential makes Better Auth *start* a
    // browser OAuth flow and answer `{ url, redirect: true }`. That's not a
    // session, and it must not parse into one — otherwise the router would send
    // a signed-out user to home.
    if (json['redirect'] == true || json['url'] is String) {
      throw const ParseException(
        'The server started a browser OAuth redirect instead of returning a '
        'session.',
      );
    }

    final userJson =
        (json['user'] as Map<String, dynamic>?) ??
        (json['data'] as Map<String, dynamic>?)?['user']
            as Map<String, dynamic>?;

    // `AuthUser.fromJson` defaults missing fields to empty strings, so it never
    // throws on an unexpected body — an empty id is the tell that this response
    // described no user at all.
    final user = AuthUser.fromJson(userJson ?? json);
    if (user.id.isEmpty) {
      throw const ParseException('The response contained no user.');
    }

    return AuthSession(token: json['token'] as String?, user: user);
  }
}
