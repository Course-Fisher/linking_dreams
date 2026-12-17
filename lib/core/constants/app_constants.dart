/// App-wide immutable constants that are not environment specific.
abstract final class AppConstants {
  const AppConstants._();

  static const String appName = 'Course Fisher';

  /// Mirror of the `version:` line in `pubspec.yaml`. Only a *fallback*: the
  /// version users see comes from the platform package via `AppInfo`, and this
  /// is what `AppInfo.load` returns when that channel is unavailable (tests).
  /// `test/app_version_test.dart` keeps it in step with pubspec.
  static const String appVersion = '1.1.4+16';

  /// Instructor sign-up flow — the web dashboard where users apply to teach.
  /// Opened in an in-app WebView from the Login and Profile screens.
  static const String instructorSignupUrl =
      'https://dashboard.coursefisher.com/signup';

  /// Account deletion, completed on the web dashboard.
  ///
  /// Must stay a link to this EXACT page, not the dashboard root: Apple's
  /// guideline 5.1.1(v) requires the app to link "directly to the page on your
  /// website where they can complete the process", and Google requires the
  /// same page to be reachable from a browser without the app. Opened from
  /// Profile → Account → Delete account via `openDeleteAccount`.
  static const String deleteAccountUrl =
      'https://dashboard.coursefisher.com/delete-account';

  /// Where a shared course link sends people. Courses have no public web page
  /// yet and the `linkingdreams://` scheme isn't tappable in chat apps, so
  /// shares point at the store listing. Swap in a per-course web URL here
  /// once one exists.
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.coursefisher.app';

  /// Local storage keys.
  static const String kAccessToken = 'access_token';
  static const String kRefreshToken = 'refresh_token';

  /// Common UI spacing scale.
  static const double spacingXs = 4;
  static const double spacingSm = 8;
  static const double spacingMd = 16;
  static const double spacingLg = 24;
  static const double spacingXl = 32;

  // ── Corner radii ───────────────────────────────────────────────────────────
  // Single source of truth for rounding across the WHOLE app. Change these two
  // values here and every card, button, chip, sheet and image reshapes with
  // them — nothing else hardcodes a radius.
  //
  //  • [radius]      — default rounding for interactive surfaces (buttons,
  //                    chips, cards, fields, badges). Udemy's look is nearly
  //                    square, so this is intentionally small.
  //  • [radiusImage] — media corners (course thumbnails, banners). Udemy uses
  //                    sharp, square image corners → 0.
  //
  // Want everything perfectly square? Set both to 0. Want it rounder again? Bump
  // [radius] back up (e.g. 12). No other file needs touching.
  static const double radius = 4;
  static const double radiusImage = 0;
}
