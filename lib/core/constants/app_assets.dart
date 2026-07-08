/// Central registry of bundled asset paths. Keeps string literals out of
/// widgets and gives a single place to rename/relocate assets.
abstract final class AppAssets {
  const AppAssets._();

  static const String _brands = 'assets/brands';

  static const String googleLogo = '$_brands/google.svg';
  static const String appleLogo = '$_brands/apple.svg';
  static const String facebookLogo = '$_brands/facebook.svg';
}
