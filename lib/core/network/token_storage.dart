import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/logger.dart';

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
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  static const String _tokenKey = 'session_token';

  final FlutterSecureStorage _storage;
  String? _cached;
  bool _loaded = false;

  @override
  Future<String?> read() async {
    if (_loaded) return _cached;
    try {
      _cached = await _storage.read(key: _tokenKey);
      _loaded = true;
    } catch (e) {
      // The Keychain/Keystore can genuinely fail to decrypt — an Android
      // auto-backup restored onto a new device, a reset keystore. Throwing here
      // propagates out of `AuthCubit.bootstrap()`, which is `unawaited`, leaving
      // the session unresolved and the router parked on the splash forever.
      //
      // Report "no token" so the launch always resolves, but deliberately leave
      // `_loaded` false and write nothing: the stored value is untouched, so a
      // transient failure recovers on the next read instead of being cached as
      // a permanent signed-out answer. Logged loudly because a *throwing* read
      // and an *empty* store both surface as "no token" to the caller.
      AppLogger.e('Token read FAILED (storage error): $e', name: 'AUTH');
      return null;
    }
    return _cached;
  }

  @override
  Future<void> write(String token) async {
    _cached = token;
    _loaded = true;
    try {
      await _storage.write(key: _tokenKey, value: token);
      final persisted = await _storage.read(key: _tokenKey);
      if (persisted == token) {
        AppLogger.i(
          'Token PERSISTED + verified (${token.length} chars)',
          name: 'AUTH',
        );
      } else {
        AppLogger.e(
          'Token write did NOT persist! wrote ${token.length} chars, '
          'read back ${persisted == null ? 'NULL' : '${persisted.length} chars'}',
          name: 'AUTH',
        );
      }
    } catch (e) {
      // Silently losing the write is exactly how a user ends up back on the
      // login screen after a restart with no clue why.
      AppLogger.e('Token write FAILED: $e', name: 'AUTH');
    }
  }

  @override
  Future<void> clear() async {
    AppLogger.e('Token CLEARED', name: 'AUTH', stackTrace: StackTrace.current);
    _cached = null;
    _loaded = true;
    await _storage.delete(key: _tokenKey);
  }

  @override
  Future<void> clearAll() async {
    // Logged with a stack trace: this is the nuclear option, and if it fires
    // anywhere other than an explicit sign-out, that stack names the culprit.
    AppLogger.e(
      'Token WIPED (clearAll)',
      name: 'AUTH',
      stackTrace: StackTrace.current,
    );
    _cached = null;
    _loaded = true;
    // deleteAll wipes every key this app has written (token + anything added
    // later), so sign-out leaves nothing behind in the Keychain/Keystore.
    await _storage.deleteAll();
  }
}
