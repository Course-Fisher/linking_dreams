import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_cubit.dart';
import 'auth_form_status.dart';

part 'reset_password_state.dart';

/// Final step of the forgot-password flow: verify the OTP and set a new password
/// in one call (`email-otp/reset-password`), then sign the user in with the new
/// password so they land on Home — exactly as the auth doc prescribes.
class ResetPasswordCubit extends AppCubit<ResetPasswordState> {
  ResetPasswordCubit(
    this._service,
    this._auth, {
    required this.email,
    required this.otp,
  }) : super(const ResetPasswordState());

  final AuthService _service;
  final AuthCubit _auth;
  final String email;
  final String otp;

  Future<void> submit(String newPassword) async {
    if (state.status.isSubmitting) return;
    emit(state.copyWith(status: AuthFormStatus.submitting, clearFailure: true));

    final reset = await _service.resetPasswordWithOtp(
      ResetPasswordOtpRequest(email: email, otp: otp, password: newPassword),
    );
    if (isClosed) return;

    if (reset case ResultFailure(:final failure)) {
      emit(state.copyWith(status: AuthFormStatus.failure, failure: failure));
      return;
    }

    // Password changed — sign in with it so the session is live.
    final signIn = await _service.signIn(
      SignInRequest(email: email, password: newPassword),
    );
    safeEmit(
      signIn.when(
        success: (session) {
          _auth.onAuthenticated(session.user);
          return state.copyWith(status: AuthFormStatus.success);
        },
        // The reset succeeded but the auto sign-in didn't (rare) — send them to
        // the login screen to sign in manually rather than swallow the success.
        failure: (_) => state.copyWith(
          status: AuthFormStatus.success,
          needsManualLogin: true,
        ),
      ),
    );
  }
}

/// Maps an OTP rejection from `reset-password` to a user-facing message, or null
/// if [failure] isn't an OTP-code problem (network/server errors fall through to
/// [Failure.displayMessage]).
String? otpRejectionMessage(Failure failure) {
  if (failure case ServerFailure(:final code)) {
    return switch (code) {
      'INVALID_OTP' => 'Incorrect code. Please try again.',
      'OTP_EXPIRED' => 'Code expired. Request a new one.',
      'TOO_MANY_ATTEMPTS' => 'Too many attempts. Request a new code.',
      _ => null,
    };
  }
  return null;
}
