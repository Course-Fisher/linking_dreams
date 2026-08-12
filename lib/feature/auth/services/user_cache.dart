import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/index.dart';

/// Last-known profile of the signed-in user, cached beside the session token.
///
/// The token answers *"is this device signed in?"*; `get-session` answers
/// *"who is it?"*. Those two questions resolve at different speeds — the token
/// is a local read, the profile is a network round-trip that can fail or hang.
/// Caching the profile lets the app enter the signed-in UI immediately (with a
/// real name and avatar) and reconcile with the server afterwards, instead of
/// blocking the splash on a request that may never land.
///
/// Only non-sensitive display fields live here, but it uses the same encrypted
/// store as the token so nothing about the user sits in plaintext on disk.
abstract interface class AuthUserCache {
  /// The last successfully-resolved user, or `null` if none is cached.
  Future<AuthUser?> read();

  /// Replaces the cached user. Called on every successful session resolve.
  Future<void> write(AuthUser user);

  /// Drops the cached user (sign-out, or a server-confirmed dead session).
  Future<void> clear();
}

/// Keychain/Keystore-backed cache, mirrored in memory so repeated reads on the
/// launch path don't pay a platform-channel round-trip.
class SecureAuthUserCache implements AuthUserCache {
  SecureAuthUserCache({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  static const String _userKey = 'session_user';

  /// Same cap, and for the same reason, as `SecureTokenStorage._readTimeout`:
  /// this read sits on the launch path too, between the token read and
  /// `AuthCubit`'s first emit. A wedged Keystore channel *blocks* rather than
  /// throwing, so without a deadline the cubit would never leave
  /// `AuthStatus.unknown` — an app that lets you in on the stored token while
  /// every login-gated screen renders its signed-out gate.
  static const Duration _readTimeout = Duration(seconds: 3);

  final FlutterSecureStorage _storage;
  AuthUser? _cached;
  bool _loaded = false;

  @override
  Future<AuthUser?> read() async {
    if (_loaded) return _cached;
    try {
      final raw = await _storage.read(key: _userKey).timeout(_readTimeout);
      _cached = raw == null
          ? null
          : AuthUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // A corrupt or unreadable cache is not worth failing a launch over —
      // treat it as "no cached user" and let `get-session` repopulate it.
      _cached = null;
    }
    _loaded = true;
    return _cached;
  }

  @override
  Future<void> write(AuthUser user) async {
    _cached = user;
    _loaded = true;
    try {
      await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
    } catch (_) {
      // Best-effort: the in-memory copy still serves this session.
    }
  }

  @override
  Future<void> clear() async {
    _cached = null;
    _loaded = true;
    try {
      await _storage.delete(key: _userKey);
    } catch (_) {
      // Ignore: `TokenStorage.clearAll()` wipes the whole namespace on sign-out.
    }
  }
}

/// In-memory implementation for tests.
class InMemoryAuthUserCache implements AuthUserCache {
  AuthUser? _user;

  @override
  Future<AuthUser?> read() async => _user;

  @override
  Future<void> write(AuthUser user) async => _user = user;

  @override
  Future<void> clear() async => _user = null;
}
