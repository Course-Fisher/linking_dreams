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

  /// Drives which eSewa environment (`live` vs `test`) the SDK targets. Kept
  /// separate from [enableLogging] so a debug build can still hit live if
  /// needed.
  final bool isProduction;

  /// eSewa merchant credentials handed to the mobile SDK. These are the public
  /// sandbox (test) credentials; swap them for live merchant values before a
  /// production release.
  final String esewaClientId;
  final String esewaSecretId;

  static AppConfig? _instance;

  /// The active configuration. Throws if [init] was not called first.
  static AppConfig get instance {
    assert(_instance != null, 'AppConfig.init() must be called before use.');
    return _instance!;
  }

  static void init() {
    _instance = const AppConfig._(
      baseUrl: 'https://linking-dreams-backend.onrender.com',
      connectTimeout: Duration(seconds: 60),
      receiveTimeout: Duration(seconds: 60),
      enableLogging: kDebugMode,
      isProduction: false,
      // eSewa sandbox merchant (ePay v2 test) credentials.
      esewaClientId:
          'JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R',
      esewaSecretId: 'BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==',
    );
  }
}
