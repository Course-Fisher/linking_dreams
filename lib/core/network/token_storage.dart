import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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

  /// Clears the session token (401 / stale-token recovery).
  Future<void> clear();

  /// Wipes **all** locally persisted data (used on explicit sign-out), so no
  /// trace of the previous session survives on the device.
  Future<void> clearAll();
}

/// In-memory implementation — handy for tests and for exercising the network
/// layer without platform channels. The token is lost on app restart.
class InMemoryTokenStorage implements TokenStorage {
  String? _token;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;

  @override
  Future<void> clear() async => _token = null;

  @override
  Future<void> clearAll() async => _token = null;
}

/// Keychain/Keystore-backed implementation via `flutter_secure_storage`.
///
/// This is the production store: the bearer token is encrypted at rest and
/// survives app restarts, so a signed-in student stays signed in. An
/// in-memory cache mirrors the value to avoid a channel round-trip on the hot
/// path (every request reads the token in [ApiInterceptor]).
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
          );

  static const String _tokenKey = 'session_token';

  final FlutterSecureStorage _storage;
  String? _cached;
  bool _loaded = false;

  @override
  Future<String?> read() async {
    if (_loaded) return _cached;
    _cached = await _storage.read(key: _tokenKey);
    _loaded = true;
    return _cached;
  }

  @override
  Future<void> write(String token) async {
    _cached = token;
    _loaded = true;
    await _storage.write(key: _tokenKey, value: token);
  }

  @override
  Future<void> clear() async {
    _cached = null;
    _loaded = true;
    await _storage.delete(key: _tokenKey);
  }

  @override
  Future<void> clearAll() async {
    _cached = null;
    _loaded = true;
    // deleteAll wipes every key this app has written (token + anything added
    // later), so sign-out leaves nothing behind in the Keychain/Keystore.
    await _storage.deleteAll();
  }
}
