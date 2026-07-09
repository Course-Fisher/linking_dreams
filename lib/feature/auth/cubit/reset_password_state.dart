part of 'reset_password_cubit.dart';

class ResetPasswordState {
  const ResetPasswordState({
    this.status = AuthFormStatus.idle,
    this.needsManualLogin = false,
    this.failure,
  });

  final AuthFormStatus status;

  /// The reset succeeded but the automatic sign-in afterwards failed, so the
  /// user should sign in manually.
  final bool needsManualLogin;

  final Failure? failure;

  ResetPasswordState copyWith({
    AuthFormStatus? status,
    bool? needsManualLogin,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return ResetPasswordState(
      status: status ?? this.status,
      needsManualLogin: needsManualLogin ?? this.needsManualLogin,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}
