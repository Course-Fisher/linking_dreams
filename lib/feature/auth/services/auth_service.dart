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

  /// Revoke the session server-side and wipe **all** local data. This is the
  /// explicit, user-initiated sign-out — the only thing allowed to erase the
  /// device's stored session.
  Future<Result<void>> signOut();

  /// Drop the local session because the *server* said it is dead (a 401, or a
  /// `get-session` that resolves to no user).
  ///
  /// Deliberately narrower than [signOut]: no sign-out request (the token it
  /// would carry is already rejected) and no `deleteAll` (which would also take
  /// unrelated local state with it). It clears the token so the app stops
  /// retrying a dead credential and the next launch resolves cleanly.
  Future<void> clearSession();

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
