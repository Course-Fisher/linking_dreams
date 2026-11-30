import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_cubit.dart';
import 'auth_form_status.dart';

part 'login_state.dart';

/// Drives the login form. On success it hands the session to [AuthCubit] (the
/// source of truth) and lets the router redirect — it never navigates itself.
class LoginCubit extends AppCubit<LoginState> {
  LoginCubit(this._service, this._auth, {this.beforeEnter})
    : super(const LoginState());

  final AuthService _service;
  final AuthCubit _auth;

  /// Runs after the server accepted the credentials but before the session is
  /// handed to [AuthCubit] (which is what moves the router). Used to ask
  /// whether the student still needs to pick interests, so a new account goes
  /// straight there instead of flashing Home first. Must not throw.
  final Future<void> Function(AuthUser user)? beforeEnter;

  Future<void> signInWithEmail({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    emit(state.copyWith(status: AuthFormStatus.submitting, clearFailure: true));

    final result = await _service.signIn(
      SignInRequest(
        email: email.trim(),
        password: password,
        rememberMe: rememberMe,
      ),
    );

    await _resolve(result);
  }

  /// Google and Apple have native SDKs wired up; anything else (Facebook) would
  /// fire a request that cannot succeed, so it says so plainly instead.
  Future<void> signInWithProvider(String provider) async {
    final start = switch (provider) {
      'google' => _service.signInWithGoogle,
      'apple' => _service.signInWithApple,
      _ => null,
    };

    if (start == null) {
      safeEmit(
        state.copyWith(
          status: AuthFormStatus.failure,
          failure: const Failure.unknown(
            'Only Google and Apple sign-in are available right now.',
          ),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        status: AuthFormStatus.submitting,
        clearFailure: true,
        pendingProvider: provider,
      ),
    );

    final result = await start();

    // A dismissed picker/sheet isn't a failure worth shouting about — drop
    // quietly back to the idle form instead of flashing an error.
    if (result case ResultFailure(failure: CancelledFailure())) {
      safeEmit(state.copyWith(status: AuthFormStatus.idle, clearFailure: true));
      return;
    }

    await _resolve(result);
  }

  Future<void> _resolve(Result<AuthSession> result) async {
    if (result case Success(:final data)) {
      await beforeEnter?.call(data.user);
      _auth.onAuthenticated(data.user);
      safeEmit(state.copyWith(status: AuthFormStatus.success));
      return;
    }
    final failure = (result as ResultFailure<AuthSession>).failure;
    safeEmit(
      state.copyWith(
        status: AuthFormStatus.failure,
        failure: failure,
        // 403 EMAIL_NOT_VERIFIED → the view routes to OTP verification.
        emailNeedsVerification: _isEmailNotVerified(failure),
      ),
    );
  }

  static bool _isEmailNotVerified(Failure failure) =>
      failure is ServerFailure && failure.code == 'EMAIL_NOT_VERIFIED';
}
