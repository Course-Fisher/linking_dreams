import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class AuthService {
  Future<Result<AuthSession>> signUp(SignUpRequest request);

  Future<Result<AuthSession>> signIn(SignInRequest request);

  Future<Result<AuthSession>> signInWithGoogle();

  Future<Result<AuthSession>> signInWithApple();

  Future<Result<AuthUser>> currentUser();

  Future<Result<void>> signOut();

  Future<void> clearSession();

  Future<Result<void>> forgetPassword(ForgetPasswordRequest request);

  Future<Result<void>> requestPasswordResetOtp(
    RequestPasswordResetOtpRequest request,
  );

  Future<Result<void>> resetPasswordWithOtp(ResetPasswordOtpRequest request);

  Future<Result<PasswordChangeOutcome>> changePassword(
    ChangePasswordRequest request,
  );

  Future<Result<void>> sendVerificationOtp(SendVerificationOtpRequest request);

  Future<Result<AuthSession>> verifyEmailOtp(VerifyEmailOtpRequest request);

  Future<Result<void>> sendVerificationEmail(String email);

  Future<String?> readToken();
}
