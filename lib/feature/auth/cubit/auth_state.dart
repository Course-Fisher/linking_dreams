part of 'auth_cubit.dart';

/// `unknown` is the pre-bootstrap state — the router shows a splash while we
/// decide. It never reappears once resolved. `guest` is a "skipped login"
/// session: the user browses the app without an account (login is optional).
enum AuthStatus { unknown, authenticated, unauthenticated, guest }

/// How the in-memory [AuthState.user] relates to the server right now.
///
/// This is deliberately *separate* from [AuthStatus]: whether we are signed in
/// and whether we last managed to reach `get-session` are different facts, and
/// collapsing them is what makes an offline launch look like a sign-out.
enum SessionSync {
  /// No session refresh has been attempted (signed out, or guest).
  idle,

  /// A `get-session` call is in flight.
  refreshing,

  /// [AuthState.user] came from cache or a previous fetch, and the most recent
  /// refresh failed for a reason that does *not* imply the session is dead
  /// (offline, timeout, 5xx). The user stays signed in; the UI may show a
  /// subtle "showing offline data" affordance.
  stale,

  /// [AuthState.user] was confirmed by the server on the last refresh.
  fresh,
}

class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.sync = SessionSync.idle,
  });

  final AuthStatus status;
  final AuthUser? user;
  final SessionSync sync;

  bool get isResolved => status != AuthStatus.unknown;
  bool get isAuthenticated => status == AuthStatus.authenticated;

  /// Browsing without an account — allowed into the app, but not signed in.
  bool get isGuest => status == AuthStatus.guest;

  /// Signed in, but the profile on screen hasn't been confirmed by the server.
  /// Useful for an offline banner — never for gating access.
  bool get isStale => isAuthenticated && sync == SessionSync.stale;

  /// Signed in but the profile hasn't loaded yet — show skeletons, not an
  /// empty state, since a user *is* on the way.
  bool get isAwaitingProfile => isAuthenticated && user == null;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    SessionSync? sync,
    bool clearUser = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      // `user ?? this.user` alone can never clear the user, which silently
      // leaks the previous account's name into a signed-out state.
      user: clearUser ? null : (user ?? this.user),
      sync: sync ?? this.sync,
    );
  }
}
