import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig._({
    required this.baseUrl,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.enableLogging,
    required this.isProduction,
    required this.esewaClientId,
    required this.esewaSecretId,
  });

  final String baseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final bool enableLogging;

  /// Drives live-vs-test behaviour for the eSewa SDK. Release builds go live.
  final bool isProduction;

  /// eSewa mobile-SDK merchant credentials. These defaults are eSewa's public
  /// **test** credentials (product_code `EPAYTEST`), which match the backend's
  /// test merchant so the server-side status check can find the transaction.
  /// Replace with the live values (kept in sync with the backend merchant) for
  /// production release builds.
  final String esewaClientId;
  final String esewaSecretId;

  static AppConfig? _instance;

  /// The active configuration. Throws if [init] was not called first.
  static AppConfig get instance {
    assert(_instance != null, 'AppConfig.init() must be called before use.');
    return _instance!;
  }

  /// The active configuration, or `null` if [init] hasn't run yet. For callers
  /// that must never throw on a missing config (e.g. [AppLogger] used in tests
  /// or during early startup).
  static AppConfig? get maybeInstance => _instance;

  static void init() {
    _instance = const AppConfig._(
      baseUrl: 'https://linking-dreams-backend.onrender.com',
      connectTimeout: Duration(seconds: 60),
      receiveTimeout: Duration(seconds: 60),
      enableLogging: kDebugMode,
      isProduction: kReleaseMode,
      esewaClientId: 'JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R',
      esewaSecretId: 'BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==',
    );
  }
}
