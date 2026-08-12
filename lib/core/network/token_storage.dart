import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/logger.dart';

abstract interface class TokenStorage {
  Future<String?> read();

  Future<void> write(String token);

  Future<void> clear();

  Future<void> clearAll();
}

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

class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  static const String _tokenKey = 'session_token';

  /// Upper bound on the platform read. The router's redirect awaits this on
  /// every navigation *including the first one off the splash screen*, so a
  /// wedged Keystore channel here would hang the launch outright. A missed
  /// deadline reads as "no token" (the user signs in again) — recoverable, in a
  /// way that never leaving splash is not.
  static const Duration _readTimeout = Duration(seconds: 3);

  final FlutterSecureStorage _storage;
  String? _cached;
  bool _loaded = false;

  @override
  Future<String?> read() async {
    if (_loaded) return _cached;
    try {
      _cached = await _storage.read(key: _tokenKey).timeout(_readTimeout);
      if (_cached != null && _cached!.isEmpty) _cached = null;
      _loaded = true;
    } catch (e) {
      AppLogger.e(
        'Token read FAILED (storage error/timeout): $e',
        name: 'AUTH',
      );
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
      AppLogger.e('Token write FAILED: $e', name: 'AUTH');
    }
  }

  @override
  Future<void> clear() async {
    AppLogger.e('Token CLEARED', name: 'AUTH', stackTrace: StackTrace.current);
    _cached = null;
    _loaded = true;
    await _delete(() => _storage.delete(key: _tokenKey));
  }

  @override
  Future<void> clearAll() async {
    AppLogger.e(
      'Token WIPED (clearAll)',
      name: 'AUTH',
      stackTrace: StackTrace.current,
    );
    _cached = null;
    _loaded = true;
    await _delete(_storage.deleteAll);
  }

  /// Both clears run on the sign-out path, where the caller has already decided
  /// the session is over. An unguarded platform failure here used to escape all
  /// the way out of `AuthCubit.signOut()` / `onSessionExpired()`, aborting the
  /// rest of the sign-out mid-way — and, because the in-memory copy above is
  /// dropped first, leaving the cubit signed out while the token stayed on disk
  /// for the next launch to find. Swallow it: the fields are already cleared, so
  /// this session is genuinely signed out either way, and a token that survives
  /// on disk is reconciled at next launch by `get-session`.
  Future<void> _delete(Future<void> Function() delete) async {
    try {
      await delete().timeout(_readTimeout);
    } catch (e) {
      AppLogger.e(
        'Token delete FAILED (storage error/timeout): $e',
        name: 'AUTH',
      );
    }
  }
}
