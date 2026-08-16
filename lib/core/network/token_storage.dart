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

  /// Upper bound on one platform read attempt. A wedged Keystore channel here
  /// would otherwise hang the launch outright; a missed deadline (after the
  /// retry below) reads as "no token" — recoverable, in a way that never
  /// leaving splash is not.
  static const Duration _readTimeout = Duration(seconds: 3);

  /// Breather before the second attempt — long enough for a transient platform
  /// hiccup to pass, short enough to be invisible under the splash screen.
  static const Duration _retryDelay = Duration(milliseconds: 150);

  final FlutterSecureStorage _storage;
  String? _cached;
  bool _loaded = false;
  Future<String?>? _inFlight;

  /// Single-flight: at cold start `AuthCubit.bootstrap()` and the session
  /// refresh both ask for the token in the same instant. Without this each
  /// spawned its own platform read, and plugin channels under concurrent
  /// first-reads are exactly where flutter_secure_storage flakes — one caller
  /// getting a transient null while another got the token is how a signed-in
  /// user briefly looked signed out at launch.
  @override
  Future<String?> read() {
    if (_loaded) return Future.value(_cached);
    return _inFlight ??= _readWithRetry().whenComplete(() => _inFlight = null);
  }

  Future<String?> _readWithRetry() async {
    for (var attempt = 1; ; attempt++) {
      try {
        final fromDisk = await _storage
            .read(key: _tokenKey)
            .timeout(_readTimeout);
        // A write()/clear() that landed while this read was in flight has
        // fresher truth than the disk snapshot we just took — don't clobber it.
        if (_loaded) return _cached;
        _cached = (fromDisk != null && fromDisk.isEmpty) ? null : fromDisk;
        _loaded = true;
        return _cached;
      } catch (e) {
        if (_loaded) return _cached; // a concurrent write already answered
        AppLogger.e(
          'Token read FAILED (attempt $attempt, storage error/timeout): $e',
          name: 'AUTH',
        );
        // One retry: a transient null here signs the user out, so it's worth
        // a second look — but only one, so a genuinely broken store still
        // resolves instead of holding the splash hostage.
        if (attempt >= 2) return null;
        await Future<void>.delayed(_retryDelay);
      }
    }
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
