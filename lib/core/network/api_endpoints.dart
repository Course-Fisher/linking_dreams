/// Relative API endpoint paths. The base url is supplied by the Dio client
/// from `AppConfig`, so only path segments live here.
///
/// See `docs/student_api.md` for the full student-facing API reference.
abstract final class ApiEndpoints {
  const ApiEndpoints._();

  // Auth
  static const String login = '/auth/login';
  static const String refresh = '/auth/refresh';

  // Home
  static const String banners = '/banners';
  static const String categories = '/categories';

  // Courses
  static const String courses = '/courses';
  static const String coursesRecommended = '/courses/recommended';

  static String courseDetail(int id) => '$courses/$id';
}
