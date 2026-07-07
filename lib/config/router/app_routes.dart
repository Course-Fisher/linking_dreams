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

  static const String search = 'search';
  static const String searchPath = '/search';

  static const String courseDetail = 'course-detail';
  static const String courseDetailPath = '/courses/:id';

  static const String myLearning = 'my-learning';
  static const String myLearningPath = '/my-learning';

  static const String wishlist = 'wishlist';
  static const String wishlistPath = '/wishlist';

  static const String profile = 'profile';
  static const String profilePath = '/profile';
}
