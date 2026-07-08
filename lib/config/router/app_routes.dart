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

  static const String courseSections = 'course-sections';
  static const String courseSectionsPath = '/courses/:courseId/sections';

  static const String sectionDetail = 'section-detail';
  static const String sectionDetailPath =
      '/courses/:courseId/sections/:sectionId';

  static const String lessonDetail = 'lesson-detail';
  static const String lessonDetailPath = '/sections/:sectionId/lessons/:lessonId';

  static const String courseReviews = 'course-reviews';
  static const String courseReviewsPath = '/courses/:courseId/reviews';

  static const String courseAnnouncements = 'course-announcements';
  static const String courseAnnouncementsPath =
      '/courses/:courseId/announcements';

  static const String courseResources = 'course-resources';
  static const String courseResourcesPath = '/courses/:courseId/resources';

  static const String myLearning = 'my-learning';
  static const String myLearningPath = '/my-learning';

  static const String wishlist = 'wishlist';
  static const String wishlistPath = '/wishlist';

  static const String profile = 'profile';
  static const String profilePath = '/profile';

  static const String editProfile = 'edit-profile';
  static const String editProfilePath = '/profile/edit';

  static const String preferences = 'preferences';
  static const String preferencesPath = '/profile/preferences';
}
