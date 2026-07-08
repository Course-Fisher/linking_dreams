/// Type-safe route names and paths used across the app.
///
/// Prefer navigating with `context.goNamed(AppRoutes.home)` /
/// `context.pushNamed(...)` using these constants so paths live in one place.
abstract final class AppRoutes {
  const AppRoutes._();

  static const String splash = 'splash';
  static const String splashPath = '/';

  static const String login = 'login';
  static const String loginPath = '/login';

  static const String signup = 'signup';
  static const String signupPath = '/signup';

  static const String forgotPassword = 'forgot-password';
  static const String forgotPasswordPath = '/forgot-password';

  static const String home = 'home';
  static const String homePath = '/home';

  /// The unauthenticated entry points — the redirect guard lets these through
  /// when there's no session.
  static const Set<String> authFlowPaths = {
    loginPath,
    signupPath,
    forgotPasswordPath,
  };
}
