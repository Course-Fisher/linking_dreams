part of 'login_cubit.dart';

class LoginState {
  const LoginState({
    this.status = AuthFormStatus.idle,
    this.failure,
    this.emailNeedsVerification = false,
  });

  final AuthFormStatus status;
  final Failure? failure;

  /// Sign-in was rejected because the email isn't verified yet — the view sends
  /// the user to the OTP screen to verify (and resend a fresh code).
  final bool emailNeedsVerification;

  LoginState copyWith({
    AuthFormStatus? status,
    Failure? failure,
    bool clearFailure = false,
    bool emailNeedsVerification = false,
  }) {
    return LoginState(
      status: status ?? this.status,
      failure: clearFailure ? null : (failure ?? this.failure),
      emailNeedsVerification: emailNeedsVerification,
    );
  }
}
