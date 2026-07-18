part of 'login_cubit.dart';

class LoginState {
  const LoginState({
    this.status = AuthFormStatus.idle,
    this.failure,
    this.emailNeedsVerification = false,
    this.pendingProvider,
  });

  final AuthFormStatus status;
  final Failure? failure;

  /// Which social provider is mid-sign-in (`'google'`, …), or null when the
  /// in-flight request is the email/password form. Lets the view put the
  /// spinner on the control the user actually tapped.
  final String? pendingProvider;

  /// Sign-in was rejected because the email isn't verified yet — the view sends
  /// the user to the OTP screen to verify (and resend a fresh code).
  final bool emailNeedsVerification;

  LoginState copyWith({
    AuthFormStatus? status,
    Failure? failure,
    bool clearFailure = false,
    bool emailNeedsVerification = false,
    String? pendingProvider,
  }) {
    return LoginState(
      status: status ?? this.status,
      failure: clearFailure ? null : (failure ?? this.failure),
      emailNeedsVerification: emailNeedsVerification,
      // Like [emailNeedsVerification], this resets unless explicitly carried —
      // a request that ends (however it ends) is no longer pending.
      pendingProvider: pendingProvider,
    );
  }
}
