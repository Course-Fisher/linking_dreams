/// Relative API endpoint paths. The base url is supplied by the Dio client
/// from `AppConfig`, so only path segments live here.
abstract final class ApiEndpoints {
  const ApiEndpoints._();

  // Auth
  static const String login = '/auth/login';
  static const String refresh = '/auth/refresh';

  // Home
  // Sample public API (JSONPlaceholder) returning a real user payload. Absolute
  // URL, so it bypasses `AppConfig.baseUrl` until the real backend is wired up;
  // swap for a relative `'/home/dashboard'` path then.
  static const String dashboard = 'https://jsonplaceholder.typicode.com/users/1';
}
