// Typed request bodies for the Better Auth endpoints. Each exposes `toJson`
// so the service layer never hand-builds maps, and null optionals are dropped
// (the API validates strictly and rejects unknown/empty fields).

/// `POST /api/auth/sign-up/email`
class SignUpRequest {
  const SignUpRequest({
    required this.name,
    required this.email,
    required this.password,
    this.phoneNumber,
    this.bio,
  });

  final String name;
  final String email;
  final String password;
  final String? phoneNumber;
  final String? bio;

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'password': password,
    // The mobile app always registers plain students.
    'accountType': 'student',
    if (phoneNumber != null && phoneNumber!.isNotEmpty)
      'phoneNumber': phoneNumber,
    if (bio != null && bio!.isNotEmpty) 'bio': bio,
  };
}

/// `POST /api/auth/sign-in/email`
class SignInRequest {
  const SignInRequest({
    required this.email,
    required this.password,
    this.rememberMe = true,
  });

  final String email;
  final String password;
  final bool rememberMe;

  Map<String, dynamic> toJson() => {
    'email': email,
    'password': password,
    'rememberMe': rememberMe,
  };
}

/// `POST /api/auth/sign-in/social`
///
/// Better Auth expects a provider id plus a credential obtained from the native
/// platform SDK (an [idToken]) or an OAuth [callbackURL]. When an [idToken] is
/// present the server verifies it directly (no browser redirect) and returns a
/// session — this is the mobile path. Better Auth wants the token *nested* as
/// `idToken: { token, accessToken? }`, not a bare string.
class SocialSignInRequest {
  const SocialSignInRequest({
    required this.provider,
    this.idToken,
    this.accessToken,
    this.callbackURL,
  });

  final String provider;
  final String? idToken;
  final String? accessToken;
  final String? callbackURL;

  Map<String, dynamic> toJson() => {
    'provider': provider,
    if (idToken != null)
      'idToken': {
        'token': idToken,
        if (accessToken != null) 'accessToken': accessToken,
      },
    if (callbackURL != null) 'callbackURL': callbackURL,
  };
}

/// `POST /api/auth/forget-password`
class ForgetPasswordRequest {
  const ForgetPasswordRequest({required this.email, this.redirectTo});

  final String email;
  final String? redirectTo;

  Map<String, dynamic> toJson() => {
    'email': email,
    if (redirectTo != null) 'redirectTo': redirectTo,
  };
}

/// `POST /api/auth/email-otp/request-password-reset` — Step 1 of the reset flow.
/// Always returns `{ success: true }` (whether or not the email is registered).
class RequestPasswordResetOtpRequest {
  const RequestPasswordResetOtpRequest({required this.email});

  final String email;

  Map<String, dynamic> toJson() => {'email': email};
}

/// `POST /api/auth/email-otp/reset-password` — Step 2 of the reset flow.
/// Verifies the 6-digit [otp] and sets [password] in one call. On a bad code the
/// API returns `400` with a `code` (`INVALID_OTP` / `OTP_EXPIRED` /
/// `TOO_MANY_ATTEMPTS`).
class ResetPasswordOtpRequest {
  const ResetPasswordOtpRequest({
    required this.email,
    required this.otp,
    required this.password,
  });

  final String email;
  final String otp;
  final String password;

  Map<String, dynamic> toJson() => {
    'email': email,
    'otp': otp,
    'password': password,
  };
}

/// `POST /api/auth/email-otp/send-verification-otp` — sign-up email verification.
/// [type] is the Better Auth OTP kind; sign-up uses `email-verification`.
class SendVerificationOtpRequest {
  const SendVerificationOtpRequest({
    required this.email,
    this.type = 'email-verification',
  });

  final String email;
  final String type;

  Map<String, dynamic> toJson() => {'email': email, 'type': type};
}

/// `POST /api/auth/change-password` — session-protected, for a user who knows
/// their password (the forgot-password OTP flow is for those who don't).
///
/// [revokeOtherSessions] signs every other device out. Better Auth implements
/// that by dropping *all* of the user's sessions — this one included — and
/// minting a fresh one, so the response carries a replacement token that has to
/// take over from the stored one (see `AuthServiceImpl.changePassword`).
class ChangePasswordRequest {
  const ChangePasswordRequest({
    required this.currentPassword,
    required this.newPassword,
    this.revokeOtherSessions = true,
  });

  final String currentPassword;
  final String newPassword;
  final bool revokeOtherSessions;

  Map<String, dynamic> toJson() => {
    'currentPassword': currentPassword,
    'newPassword': newPassword,
    'revokeOtherSessions': revokeOtherSessions,
  };
}

/// `POST /api/auth/email-otp/verify-email` — verifies the sign-up [otp].
class VerifyEmailOtpRequest {
  const VerifyEmailOtpRequest({required this.email, required this.otp});

  final String email;
  final String otp;

  Map<String, dynamic> toJson() => {'email': email, 'otp': otp};
}
