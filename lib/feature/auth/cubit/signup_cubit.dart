import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_form_status.dart';

part 'signup_state.dart';

/// Drives the sign-up form. Registering the account does **not** sign the user
/// in — the view then sends them to the OTP screen, and verifying the emailed
/// code is what promotes them to a real session (see [OtpVerificationCubit]).
class SignupCubit extends AppCubit<SignupState> {
  SignupCubit(this._service) : super(const SignupState());

  final AuthService _service;

  Future<void> submit({
    required String name,
    required String email,
    required String password,
    String? phoneNumber,
    String? bio,
  }) async {
    emit(state.copyWith(status: AuthFormStatus.submitting, clearFailure: true));

    final result = await _service.signUp(
      SignUpRequest(
        name: name.trim(),
        email: email.trim(),
        password: password,
        phoneNumber: phoneNumber?.trim(),
        bio: bio?.trim(),
      ),
    );

    safeEmit(
      result.when(
        // Account created — the view routes to email OTP verification next.
        success: (_) => state.copyWith(status: AuthFormStatus.success),
        failure: (failure) =>
            state.copyWith(status: AuthFormStatus.failure, failure: failure),
      ),
    );
  }
}
