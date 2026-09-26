import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_cubit.dart';
import 'auth_form_status.dart';

part 'login_state.dart';

/// Drives the login form. On success it hands the session to [AuthCubit] (the
/// source of truth) and lets the router redirect — it never navigates itself.
class LoginCubit extends AppCubit<LoginState> {
  LoginCubit(this._service, this._auth) : super(const LoginState());

  final AuthService _service;
  final AuthCubit _auth;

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

    _resolve(result);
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

    _resolve(result);
  }

  void _resolve(Result<AuthSession> result) {
    safeEmit(
      result.when(
        success: (session) {
          _auth.onAuthenticated(session.user);
          return state.copyWith(status: AuthFormStatus.success);
        },
        failure: (failure) => state.copyWith(
          status: AuthFormStatus.failure,
          failure: failure,
          // 403 EMAIL_NOT_VERIFIED → the view routes to OTP verification.
          emailNeedsVerification: _isEmailNotVerified(failure),
        ),
      ),
    );
  }

  static bool _isEmailNotVerified(Failure failure) =>
      failure is ServerFailure && failure.code == 'EMAIL_NOT_VERIFIED';
}
