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
    if (phoneNumber != null && phoneNumber!.isNotEmpty) 'phoneNumber': phoneNumber,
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
/// Better Auth expects a provider id plus a credential obtained from the
/// platform SDK (`idToken`) or an OAuth callback URL. The [idToken] is left
/// optional here so the endpoint is ready the moment a native Google/Apple/
/// Facebook sign-in is wired up.
class SocialSignInRequest {
  const SocialSignInRequest({
    required this.provider,
    this.idToken,
    this.callbackURL,
  });

  final String provider;
  final String? idToken;
  final String? callbackURL;

  Map<String, dynamic> toJson() => {
    'provider': provider,
    if (idToken != null) 'idToken': idToken,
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
