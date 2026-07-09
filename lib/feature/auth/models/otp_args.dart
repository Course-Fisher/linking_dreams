/// Why the OTP screen is being shown. It drives the on-screen copy, which send
/// endpoint the code comes from, and what happens once the 6 digits are entered:
///
///  * [signup] — verifies the emailed code (`verify-email`) and enters the app.
///  * [passwordReset] — hands the code to the reset-password screen, which sets
///    the new password (the code is verified there, in one call).
enum OtpPurpose { signup, passwordReset }

extension OtpPurposeX on OtpPurpose {
  String get title => switch (this) {
    OtpPurpose.signup => 'Verify your email',
    OtpPurpose.passwordReset => 'Verify it\'s you',
  };

  /// Sentence that precedes the (bolded) email on the OTP screen.
  String get lead => switch (this) {
    OtpPurpose.signup =>
      'Enter the 6-digit code we sent to confirm your account at',
    OtpPurpose.passwordReset => 'Enter the 6-digit code we just sent to',
  };

  /// Label of the OTP screen's primary action.
  String get ctaLabel => switch (this) {
    OtpPurpose.signup => 'Verify',
    OtpPurpose.passwordReset => 'Continue',
  };
}

/// Route payload for the OTP screen. Passed via GoRouter `extra` so the email
/// never appears in the URL.
class OtpVerificationArgs {
  const OtpVerificationArgs({required this.email, required this.purpose});

  final String email;
  final OtpPurpose purpose;
}

/// Route payload for the reset-password screen — the verified email and the
/// entered code, which are submitted together with the new password.
class ResetPasswordArgs {
  const ResetPasswordArgs({required this.email, required this.otp});

  final String email;
  final String otp;
}
