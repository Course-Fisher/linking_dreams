part of 'auth_cubit.dart';

/// `unknown` is the pre-bootstrap state — the router shows a splash while we
/// decide. It never reappears once resolved.
enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({this.status = AuthStatus.unknown, this.user});

  final AuthStatus status;
  final AuthUser? user;

  bool get isResolved => status != AuthStatus.unknown;
  bool get isAuthenticated => status == AuthStatus.authenticated;

  AuthState copyWith({AuthStatus? status, AuthUser? user}) {
    return AuthState(status: status ?? this.status, user: user ?? this.user);
  }
}
