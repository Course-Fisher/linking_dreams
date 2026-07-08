part of 'signup_cubit.dart';

class SignupState {
  const SignupState({this.status = AuthFormStatus.idle, this.failure});

  final AuthFormStatus status;
  final Failure? failure;

  SignupState copyWith({
    AuthFormStatus? status,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return SignupState(
      status: status ?? this.status,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}
