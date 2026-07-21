import 'dart:async';

import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'auth_state.dart';

/// The single source of truth for *who is signed in*.
///
/// ## The rule this class enforces
///
/// Two separate questions, two separate authorities:
///
/// * **"Is this device signed in?"** — answered by the stored token, locally
///   and instantly. Only an explicit server rejection (401/403) may revoke it.
/// * **"Who is signed in?"** — answered by `get-session`, always. Every
///   sign-in path reconciles through [refreshSession] so the profile has
///   exactly one origin, even though sign-in/verify-email also return a `user`.
///
/// Collapsing those two — treating any `get-session` failure as "signed out" —
/// means a flaky network logs the user out of a perfectly valid session. So a
/// failed refresh downgrades [SessionSync], never [AuthStatus]; only
/// [onSessionExpired] (a real 401) tears the session down.
///
/// Registered as a singleton and consumed by the router's redirect guard: when
/// [AuthStatus] flips, the router re-runs and moves the user between the auth
/// screens and the app. Form cubits ([LoginCubit], [SignupCubit]) don't route
/// themselves — they hand a resolved session to [onAuthenticated] and let this
/// cubit + the router do the navigation.
class AuthCubit extends AppCubit<AuthState> {
  AuthCubit(this._service, this._userCache) : super(const AuthState());

  final AuthService _service;
  final AuthUserCache _userCache;

  /// In-flight [refreshSession] call. Concurrent callers (launch + resume +
  /// a screen's pull-to-refresh) share one request instead of stampeding
  /// `get-session`.
  Future<void>? _refreshInFlight;

  /// Resolve the launch state. Called once at startup.
  ///
  /// Deliberately does **not** await the network before leaving the splash:
  /// the token decides admission, the cached profile fills the UI, and
  /// `get-session` reconciles in the background. An offline launch therefore
  /// lands on Home with the user's name already rendered.
  Future<void> bootstrap() async {
    try {
      await _bootstrap();
    } catch (e) {
      // Nothing in here may leave [AuthStatus.unknown] standing: the router
      // holds on the splash until the session resolves, and this call is
      // `unawaited` in the service locator, so an escaping error would strand
      // the app on the splash screen with no way forward.
      AppLogger.e(
        'Bootstrap failed, resolving as signed out: $e',
        name: 'AUTH',
      );
      safeEmit(const AuthState(status: AuthStatus.unauthenticated));
    }
  }

  Future<void> _bootstrap() async {
    final token = await _service.readToken();
    AppLogger.i(
      'Launch: stored token = ${token == null ? 'NULL' : '${token.length} chars'}',
      name: 'AUTH',
    );
    if (token == null || token.isEmpty) {
      // No token: nothing to validate, and any cached profile is a leftover.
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

  /// Fetch the session from the server and reconcile local state with it.
  ///
  /// Safe to call as often as you like — on launch, on app resume, after any
  /// sign-in, after a profile edit. Concurrent calls share one request, and
  /// calls made while signed out are a no-op.
  Future<void> refreshSession() {
    // if (!state.isAuthenticated) return Future.value();
    return _refreshInFlight ??= _refreshSession().whenComplete(
      () => _refreshInFlight = null,
    );
  }

  Future<void> _refreshSession() async {
    if (state.sync != SessionSync.refreshing) {
      safeEmit(state.copyWith(sync: SessionSync.refreshing));
    }

    AppLogger.i('Calling get-session...', name: 'AUTH');
    final result = await _service.currentUser();
    AppLogger.i(
      'get-session -> ${result is Success ? 'SUCCESS' : 'FAILURE '
                '${(result as ResultFailure).failure.runtimeType}'}',
      name: 'AUTH',
    );

    // Signed out (or expired) while the request was in flight — the answer is
    // about a session that no longer exists, so applying it would resurrect it.
    if (!state.isAuthenticated) return;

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
          'Session refresh failed, staying signed in: ${failure.runtimeType}',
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

  Future<void> onSessionExpired() async {
    if (!state.isAuthenticated) return;
    safeEmit(
      const AuthState(
        status: AuthStatus.unauthenticated,
        sync: SessionSync.idle,
      ),
    );
    await _userCache.clear();

    await _service.signOut();
  }

  void continueAsGuest() {
    safeEmit(const AuthState(status: AuthStatus.guest, sync: SessionSync.idle));
  }

  /// Revoke the session and return to the signed-out state.
  Future<void> signOut() async {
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
