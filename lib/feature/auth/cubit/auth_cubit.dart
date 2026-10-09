import 'dart:async';

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'auth_state.dart';

class AuthCubit extends AppCubit<AuthState> {
  AuthCubit(this._service, this._userCache) : super(const AuthState());

  final AuthService _service;
  final AuthUserCache _userCache;
  Future<void>? _refreshInFlight;
  int _sessionGeneration = 0;

  Future<void> bootstrap() async {
    try {
      await _bootstrap();
    } catch (e) {
      AppLogger.e(
        'Bootstrap failed, resolving as signed out: $e',
        name: 'AUTH',
      );
      safeEmit(const AuthState(status: AuthStatus.unauthenticated));
      // Resolving as signed out has to mean signed out *everywhere*. Emitting
      // alone left the token on disk, and the router used to read that token to
      // decide who may be in the app — so the app let the user in while every
      // login-gated screen showed its signed-out gate, and the login screen
      // itself bounced back to home. The router no longer trusts the token over
      // this cubit, but the two must not drift apart in the first place.
      try {
        await _userCache.clear();
        await _service.clearSession();
      } catch (e) {
        AppLogger.e('Bootstrap cleanup failed: $e', name: 'AUTH');
      }
    }
  }

  Future<void> _bootstrap() async {
    final token = await _service.readToken();
    AppLogger.i(
      'Launch: stored token = ${token == null ? 'NULL' : '${token.length} chars'}',
      name: 'AUTH',
    );
    if (token == null || token.isEmpty) {
      AppLogger.i('Launch: no token, skipping get-session', name: 'AUTH');
      await _userCache.clear();
      safeEmit(const AuthState(status: AuthStatus.unauthenticated));
      return;
    }

    final cachedUser = await _userCache.read();
    safeEmit(
      AuthState(
        status: AuthStatus.authenticated,
        user: cachedUser,
        sync: SessionSync.refreshing,
      ),
    );

    await refreshSession();
  }

  Future<void> refreshSession() {
    return _refreshInFlight ??= _refreshSession().whenComplete(
      () => _refreshInFlight = null,
    );
  }

  Future<void> _refreshSession() async {
    final token = await _service.readToken();
    if (token == null || token.isEmpty) {
      AppLogger.i('No stored token — skipping get-session', name: 'AUTH');
      if (state.status != AuthStatus.guest) {
        _sessionGeneration++;
        safeEmit(
          const AuthState(
            status: AuthStatus.unauthenticated,
            sync: SessionSync.idle,
          ),
        );
        await _userCache.clear();
      }
      return;
    }

    if (state.sync != SessionSync.refreshing) {
      safeEmit(state.copyWith(sync: SessionSync.refreshing));
    }

    final generation = _sessionGeneration;

    AppLogger.i(
      'Calling get-session with Bearer token (${token.length} chars)...',
      name: 'AUTH',
    );
    final result = await _service.currentUser();
    AppLogger.i(
      'get-session -> ${result is Success ? 'SUCCESS' : 'FAILURE '
                '${(result as ResultFailure).failure.runtimeType}'}',
      name: 'AUTH',
    );

    if (generation != _sessionGeneration) {
      AppLogger.i('Discarding get-session: session changed', name: 'AUTH');
      return;
    }

    switch (result) {
      case Success(:final data):
        await _userCache.write(data);
        safeEmit(
          AuthState(
            status: AuthStatus.authenticated,
            user: data,
            sync: SessionSync.fresh,
          ),
        );

      case ResultFailure(failure: UnauthorizedFailure()):
        await onSessionExpired();

      case ResultFailure(:final failure):
        AppLogger.i(
          'Session refresh failed, keeping current status: '
          '${failure.runtimeType}',
          name: 'AUTH',
        );
        safeEmit(state.copyWith(sync: SessionSync.stale));
    }
  }

  Future<void> onAuthenticated(AuthUser user) async {
    await _userCache.write(user);
    safeEmit(
      AuthState(
        status: AuthStatus.authenticated,
        user: user,
        sync: SessionSync.refreshing,
      ),
    );
    await refreshSession();
  }

  /// Folds a profile edit into the session user — name, photo, phone, bio —
  /// so the Home greeting and avatar follow the edit without a re-fetch. The
  /// cache is updated too, or the old name would come back at next launch.
  void updateUser({
    String? name,
    String? image,
    String? phoneNumber,
    String? bio,
  }) {
    final user = state.user;
    if (user == null) return;
    final updated = user.copyWith(
      name: name,
      image: image,
      phoneNumber: phoneNumber,
      bio: bio,
    );
    safeEmit(state.copyWith(user: updated));
    unawaited(_userCache.write(updated));
  }

  Future<void> onSessionExpired() async {
    if (state.status == AuthStatus.unauthenticated) return;
    _sessionGeneration++;
    safeEmit(
      const AuthState(
        status: AuthStatus.unauthenticated,
        sync: SessionSync.idle,
      ),
    );
    await _userCache.clear();
    await _service.clearSession();
  }

  void continueAsGuest() {
    _sessionGeneration++;
    safeEmit(const AuthState(status: AuthStatus.guest, sync: SessionSync.idle));
  }

  Future<void> signOut() async {
    _sessionGeneration++;
    await _service.signOut();
    await _userCache.clear();
    safeEmit(
      const AuthState(
        status: AuthStatus.unauthenticated,
        sync: SessionSync.idle,
      ),
    );
  }
}
