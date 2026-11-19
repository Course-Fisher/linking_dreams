part of 'change_password_cubit.dart';

class ChangePasswordState {
  const ChangePasswordState({
    this.status = AuthFormStatus.idle,
    this.sessionEnded = false,
    this.failure,
  });

  final AuthFormStatus status;

  /// The password changed, but this device's session was revoked with the rest
  /// and no replacement token arrived — the user has to sign in again.
  final bool sessionEnded;

  final Failure? failure;

  ChangePasswordState copyWith({
    AuthFormStatus? status,
    bool? sessionEnded,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return ChangePasswordState(
      status: status ?? this.status,
      sessionEnded: sessionEnded ?? this.sessionEnded,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}
