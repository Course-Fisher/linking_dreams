import '../../../core/index.dart';
import '../models/index.dart';

/// The auth network boundary. Every method returns a [Result] so the cubits
/// never see Dio or parsing errors — only success data or a domain [Failure].
abstract interface class AuthService {
  /// Register a student with email + password. Persists the returned token.
  Future<Result<AuthSession>> signUp(SignUpRequest request);

  /// Sign in with email + password. Persists the returned token.
  Future<Result<AuthSession>> signIn(SignInRequest request);

  /// Sign in through a social provider (Google / Apple / Facebook).
  Future<Result<AuthSession>> signInSocial(SocialSignInRequest request);

  /// Fetch the current session's user, validating the stored token.
  Future<Result<AuthUser>> currentUser();

  /// Revoke the session server-side and clear the local token.
  Future<Result<void>> signOut();

  /// Trigger a password-reset email.
  Future<Result<void>> forgetPassword(ForgetPasswordRequest request);

  /// Resend the email-verification link for [email].
  Future<Result<void>> sendVerificationEmail(String email);

  /// The locally stored bearer token, if any (used to decide the launch route).
  Future<String?> readToken();
}
