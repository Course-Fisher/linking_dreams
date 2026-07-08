part of 'forgot_password_cubit.dart';

class ForgotPasswordState {
  const ForgotPasswordState({this.status = AuthFormStatus.idle, this.failure});

  final AuthFormStatus status;
  final Failure? failure;

  ForgotPasswordState copyWith({
    AuthFormStatus? status,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return ForgotPasswordState(
      status: status ?? this.status,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}
