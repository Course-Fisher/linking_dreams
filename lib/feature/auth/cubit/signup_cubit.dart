import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';
import 'auth_cubit.dart';
import 'auth_form_status.dart';

part 'signup_state.dart';

/// Drives the sign-up form. Mirrors [LoginCubit]: on success it promotes the
/// new user via [AuthCubit] and the router takes them into the app.
class SignupCubit extends AppCubit<SignupState> {
  SignupCubit(this._service, this._auth) : super(const SignupState());

  final AuthService _service;
  final AuthCubit _auth;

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
        success: (session) {
          _auth.onAuthenticated(session.user);
          return state.copyWith(status: AuthFormStatus.success);
        },
        failure: (failure) =>
            state.copyWith(status: AuthFormStatus.failure, failure: failure),
      ),
    );
  }
}
