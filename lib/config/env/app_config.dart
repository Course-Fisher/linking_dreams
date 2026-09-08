import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig._({
    required this.baseUrl,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.enableLogging,
    required this.googleServerClientId,
    required this.googleIosClientId,
    required this.isProduction,
    required this.esewaClientId,
    required this.esewaSecretId,
  });

  final String baseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final bool enableLogging;

  final String googleServerClientId;

  final String? googleIosClientId;

  final bool isProduction;

  final String esewaClientId;
  final String esewaSecretId;

  static AppConfig? _instance;

  static AppConfig get instance {
    assert(_instance != null, 'AppConfig.init() must be called before use.');
    return _instance!;
  }

  static AppConfig? get maybeInstance => _instance;

  static void init() {
    _instance = const AppConfig._(
      baseUrl: 'https://linking-dreams-backend.onrender.com',
      connectTimeout: Duration(minutes: 3),
      receiveTimeout: Duration(minutes: 3),
      enableLogging: kDebugMode,

      // Must be the *web* OAuth client the backend's Better Auth Google
      // provider is configured with (token `aud` is checked against it), and
      // it must exist: the previous id (...siba9pf8...) was deleted in Google
      // Cloud, which Credential Manager reports as "[28444] Developer console
      // is not set up correctly". Verify with
      //   curl -sL "https://accounts.google.com/o/oauth2/v2/auth?client_id=<id>&redirect_uri=https://localhost&response_type=code&scope=openid" | grep -o "deleted_client"
      googleServerClientId:
          '881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com',
      googleIosClientId: null,
      isProduction: kReleaseMode,
      esewaClientId: 'JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R',
      esewaSecretId: 'BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==',
    );
  }
}
