/// Stores the Better Auth session token used as `Authorization: Bearer <token>`.
///
/// Kept as an abstraction so the backing store can change without touching the
/// interceptor or the auth flow. The token arrives in the `set-auth-token`
/// response header (captured automatically by [ApiInterceptor]) and in the
/// sign-in/up response body.
abstract interface class TokenStorage {
  /// The current session token, or `null` when signed out.
  Future<String?> read();

  /// Persists [token] as the active session token.
  Future<void> write(String token);

  /// Clears the session token (sign-out / 401).
  Future<void> clear();
}

/// In-memory implementation — enough to wire up and exercise the network layer.
///
/// The token is lost on app restart. For real sessions, swap this for a
/// `flutter_secure_storage`-backed implementation in the service locator; no
/// other code changes because everything depends on [TokenStorage].
class InMemoryTokenStorage implements TokenStorage {
  String? _token;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;

  @override
  Future<void> clear() async => _token = null;
}
