/// Relative API endpoint paths. The base url is supplied by the Dio client
/// from `AppConfig`, so only path segments live here.
///
/// See `docs/student_api.md` for the full student-facing API reference.
abstract final class ApiEndpoints {
  const ApiEndpoints._();

  // Auth
  static const String login = '/auth/login';
  static const String refresh = '/auth/refresh';

  // Profile & Preferences
  static const String studentsMe = '/students/me';
  static const String studentsMePreferences = '/students/me/preferences';

  // Home
  static const String banners = '/banners';
  static const String categories = '/categories';

  // Courses
  static const String courses = '/courses';
  static const String coursesRecommended = '/courses/recommended';

  static String courseDetail(int id) => '$courses/$id';
  static String courseSections(int courseId) => '$courses/$courseId/sections';
  static String courseSectionDetail(int courseId, int sectionId) =>
      '$courses/$courseId/sections/$sectionId';
  static String courseReviews(int courseId) => '$courses/$courseId/reviews';
  static String courseAnnouncements(int courseId) =>
      '$courses/$courseId/announcements';
  static String courseResources(int courseId) => '$courses/$courseId/resources';

  // Sections & Lessons
  static String sectionLessons(int sectionId) => '/sections/$sectionId/lessons';
  static String lessonDetail(int sectionId, int lessonId) =>
      '/sections/$sectionId/lessons/$lessonId';

  // Enrollments (My Learning)
  static const String enrollmentsHistory = '/enrollments/history';
  static String enrollmentDetail(int id) => '/enrollments/$id';
  static String enrollmentByCourse(int courseId) =>
      '/enrollments/course/$courseId';

  // Wishlist
  static const String wishlists = '/wishlists';
  static String wishlistItem(int id) => '/wishlists/$id';
}
