/// App-wide immutable constants that are not environment specific.
abstract final class AppConstants {
  const AppConstants._();

  static const String appName = 'Linking Dreams';
  static const String appVersion = '1.0.0+1';

  /// Local storage keys.
  static const String kAccessToken = 'access_token';
  static const String kRefreshToken = 'refresh_token';

  /// Common UI spacing scale.
  static const double spacingXs = 4;
  static const double spacingSm = 8;
  static const double spacingMd = 16;
  static const double spacingLg = 24;
  static const double spacingXl = 32;

  static const double radius = 12;
}
