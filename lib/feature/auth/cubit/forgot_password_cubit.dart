import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_form_status.dart';

part 'forgot_password_state.dart';

/// Sends a password-reset email. No session side effects — purely a one-shot
/// request whose success/failure the view reflects.
class ForgotPasswordCubit extends AppCubit<ForgotPasswordState> {
  ForgotPasswordCubit(this._service) : super(const ForgotPasswordState());

  final AuthService _service;

  Future<void> submit(String email) async {
    emit(state.copyWith(status: AuthFormStatus.submitting, clearFailure: true));

    final result = await _service.forgetPassword(
      ForgetPasswordRequest(email: email.trim()),
    );

    safeEmit(
      result.when(
        success: (_) => state.copyWith(status: AuthFormStatus.success),
        failure: (failure) =>
            state.copyWith(status: AuthFormStatus.failure, failure: failure),
      ),
    );
  }
}
