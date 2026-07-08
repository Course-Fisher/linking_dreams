import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'auth_state.dart';

/// The single source of truth for *who is signed in*.
///
/// Registered as a singleton and consumed by the router's redirect guard: when
/// [status] flips, the router re-runs and moves the user between the auth
/// screens and the app. Form cubits ([LoginCubit], [SignupCubit]) don't route
/// themselves — they hand a resolved session to [onAuthenticated] and let this
/// cubit + the router do the navigation.
class AuthCubit extends AppCubit<AuthState> {
  AuthCubit(this._service) : super(const AuthState());

  final AuthService _service;

  /// Resolve the launch state: if a token is stored, validate it and load the
  /// user; otherwise we're signed out. Called once at startup.
  Future<void> bootstrap() async {
    final token = await _service.readToken();
    if (token == null || token.isEmpty) {
      safeEmit(const AuthState(status: AuthStatus.unauthenticated));
      return;
    }

    final result = await _service.currentUser();
    safeEmit(
      result.when(
        success: (user) =>
            AuthState(status: AuthStatus.authenticated, user: user),
        failure: (failure) {
          // Stale/invalid token → drop it so the next sign-in starts clean.
          if (failure is UnauthorizedFailure) _service.signOut();
          return const AuthState(status: AuthStatus.unauthenticated);
        },
      ),
    );
  }

  /// Promote to the signed-in state. Called by the form cubits on success.
  void onAuthenticated(AuthUser user) {
    safeEmit(AuthState(status: AuthStatus.authenticated, user: user));
  }

  /// Enter the app without signing in ("Skip"). Ephemeral — a relaunch
  /// resolves back to signed-out until the user actually logs in.
  void continueAsGuest() {
    safeEmit(const AuthState(status: AuthStatus.guest));
  }

  /// Revoke the session and return to the signed-out state.
  Future<void> signOut() async {
    await _service.signOut();
    safeEmit(const AuthState(status: AuthStatus.unauthenticated));
  }
}
