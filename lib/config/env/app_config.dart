import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig._({
    required this.baseUrl,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.enableLogging,
    required this.googleServerClientId,
  });

  final String baseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final bool enableLogging;

  /// The **web** OAuth client id (Google Cloud project `coursefisher`). Passed to
  /// the native Google Sign-In SDK as `serverClientId` so the returned ID token
  /// is minted for the backend's audience — Better Auth verifies it against this
  /// same id. Public by design; the matching client *secret* lives only on the
  /// server (Better Auth's Google provider) and is never shipped in the app.
  final String googleServerClientId;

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
      googleServerClientId:
          '135537113025-gpv7c5mpoas492r2nv2ftau87n3pm7tq.apps.googleusercontent.com',
    );
  }
}
