import '../../../core/index.dart';
import '../models/index.dart';

/// The auth network boundary. Every method returns a [Result] so the cubits
/// never see Dio or parsing errors — only success data or a domain [Failure].
abstract interface class AuthService {
  /// Register a student with email + password. Persists the returned token.
  Future<Result<AuthSession>> signUp(SignUpRequest request);

  /// Sign in with email + password. Persists the returned token.
  Future<Result<AuthSession>> signIn(SignInRequest request);

  /// Sign in with Google: run the native picker for an ID token, then exchange
  /// it with the backend for a session. Persists the returned token.
  ///
  /// A cancelled picker is a [Failure], never a session — so callers can treat
  /// any [Success] as "really signed in".
  Future<Result<AuthSession>> signInWithGoogle();

  /// Fetch the current session's user, validating the stored token.
  Future<Result<AuthUser>> currentUser();

  /// Revoke the session server-side and clear the local token.
  Future<Result<void>> signOut();

  /// Trigger a link-based password-reset email (web dashboard flow).
  Future<Result<void>> forgetPassword(ForgetPasswordRequest request);

  /// Password reset — Step 1: email a 6-digit reset code.
  Future<Result<void>> requestPasswordResetOtp(
    RequestPasswordResetOtpRequest request,
  );

  /// Password reset — Step 2: verify the code and set a new password.
  Future<Result<void>> resetPasswordWithOtp(ResetPasswordOtpRequest request);

  /// Sign-up verification — send the email-verification OTP.
  Future<Result<void>> sendVerificationOtp(SendVerificationOtpRequest request);

  /// Sign-up verification — verify the email-verification OTP. On success the
  /// email is verified and a session is returned (auto sign-in) and persisted.
  Future<Result<AuthSession>> verifyEmailOtp(VerifyEmailOtpRequest request);

  /// Resend the email-verification link for [email].
  Future<Result<void>> sendVerificationEmail(String email);

  /// The locally stored bearer token, if any (used to decide the launch route).
  Future<String?> readToken();
}
