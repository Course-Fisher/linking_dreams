part of 'login_cubit.dart';

class LoginState {
  const LoginState({this.status = AuthFormStatus.idle, this.failure});

  final AuthFormStatus status;
  final Failure? failure;

  LoginState copyWith({
    AuthFormStatus? status,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return LoginState(
      status: status ?? this.status,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}
