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
    final token = await _service.readToken();
    if (token == null || token.isEmpty) {
      // No token: nothing to validate, and any cached profile is a leftover.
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
    if (!state.isAuthenticated) return Future.value();
    return _refreshInFlight ??= _refreshSession().whenComplete(
      () => _refreshInFlight = null,
    );
  }

  Future<void> _refreshSession() async {
    if (state.sync != SessionSync.refreshing) {
      safeEmit(state.copyWith(sync: SessionSync.refreshing));
    }

    final result = await _service.currentUser();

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

      // The server explicitly says this session is dead. This is the *only*
      // failure that may sign the user out.
      case ResultFailure(failure: UnauthorizedFailure()):
        await onSessionExpired();

      // Offline, timeout, 5xx, parse error — the session is very likely still
      // valid, we just couldn't confirm it. Stay signed in on whatever profile
      // we already have and mark it stale so the UI can say so.
      case ResultFailure(:final failure):
        AppLogger.i(
          'Session refresh failed, staying signed in: ${failure.runtimeType}',
          name: 'AUTH',
        );
        safeEmit(state.copyWith(sync: SessionSync.stale));
    }
  }

  /// Promote to the signed-in state. Called by the form cubits on success with
  /// the `user` from the sign-in / verify-email response.
  ///
  /// That user is used only to render the first frame without a flicker; the
  /// [refreshSession] fired immediately after is what makes `get-session` the
  /// canonical source, so the profile can never drift between the two payloads.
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

  /// The server rejected our token (401/403) — from `get-session` or from any
  /// other endpoint via the interceptor. Tear the session down for real.
  ///
  /// Idempotent: several in-flight requests can 401 at once, and only the
  /// first does the work.
  Future<void> onSessionExpired() async {
    if (!state.isAuthenticated) return;
    safeEmit(
      const AuthState(
        status: AuthStatus.unauthenticated,
        sync: SessionSync.idle,
      ),
    );
    await _userCache.clear();
    // Best-effort revoke + local wipe; the state above has already flipped so
    // the router doesn't wait on the network to get the user off a dead session.
    await _service.signOut();
  }

  /// Enter the app without signing in ("Skip"). Ephemeral — a relaunch
  /// resolves back to signed-out until the user actually logs in.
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
