part of 'auth_cubit.dart';

/// `unknown` is the pre-bootstrap state — the router shows a splash while we
/// decide. It never reappears once resolved. `guest` is a "skipped login"
/// session: the user browses the app without an account (login is optional).
enum AuthStatus { unknown, authenticated, unauthenticated, guest }

class AuthState {
  const AuthState({this.status = AuthStatus.unknown, this.user});

  final AuthStatus status;
  final AuthUser? user;

  bool get isResolved => status != AuthStatus.unknown;
  bool get isAuthenticated => status == AuthStatus.authenticated;

  /// Browsing without an account — allowed into the app, but not signed in.
  bool get isGuest => status == AuthStatus.guest;

  AuthState copyWith({AuthStatus? status, AuthUser? user}) {
    return AuthState(status: status ?? this.status, user: user ?? this.user);
  }
}
