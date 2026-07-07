/// Type-safe route names and paths used across the app.
///
/// Prefer navigating with `context.goNamed(AppRoutes.home)` /
/// `context.pushNamed(...)` using these constants so paths live in one place.
abstract final class AppRoutes {
  const AppRoutes._();

  static const String splash = 'splash';
  static const String splashPath = '/';

  static const String home = 'home';
  static const String homePath = '/home';
}
