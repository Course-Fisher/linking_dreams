import 'package:flutter/foundation.dart';

/// Runtime flavors the app can be built for.
enum AppFlavor { dev, staging, prod }

/// Centralised, environment-aware configuration.
///
/// [AppConfig.init] should be called once from `main` before the app runs.
/// Everything the rest of the app needs (base url, timeouts, feature flags)
/// is read from the immutable [instance].
class AppConfig {
  const AppConfig._({
    required this.flavor,
    required this.baseUrl,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.enableLogging,
  });

  final AppFlavor flavor;
  final String baseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final bool enableLogging;

  static AppConfig? _instance;

  /// The active configuration. Throws if [init] was not called first.
  static AppConfig get instance {
    assert(_instance != null, 'AppConfig.init() must be called before use.');
    return _instance!;
  }

  static void init(AppFlavor flavor) {
    _instance = _configFor(flavor);
  }

  bool get isProd => flavor == AppFlavor.prod;

  static AppConfig _configFor(AppFlavor flavor) {
    switch (flavor) {
      case AppFlavor.prod:
        return const AppConfig._(
          flavor: AppFlavor.prod,
          baseUrl: 'https://api.linkingdreams.com',
          connectTimeout: Duration(seconds: 20),
          receiveTimeout: Duration(seconds: 20),
          enableLogging: false,
        );
      case AppFlavor.staging:
        return const AppConfig._(
          flavor: AppFlavor.staging,
          baseUrl: 'https://staging.api.linkingdreams.com',
          connectTimeout: Duration(seconds: 20),
          receiveTimeout: Duration(seconds: 20),
          enableLogging: true,
        );
      case AppFlavor.dev:
        return AppConfig._(
          flavor: AppFlavor.dev,
          baseUrl: 'https://dev.api.linkingdreams.com',
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          enableLogging: kDebugMode,
        );
    }
  }
}
