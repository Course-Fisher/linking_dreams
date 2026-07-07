import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig._({
    required this.baseUrl,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.enableLogging,
  });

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

  static void init() {
    _instance = const AppConfig._(
      baseUrl: 'https://linking-dreams-backend.onrender.com',
      connectTimeout: Duration(seconds: 30),
      receiveTimeout: Duration(seconds: 30),
      enableLogging: kDebugMode,
    );
  }
}
