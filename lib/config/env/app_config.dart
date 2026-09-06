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

      googleServerClientId:
          '881310562687-siba9pf8gv23msm1ob5hmmhkl8026aka.apps.googleusercontent.com',
      googleIosClientId: null,
      isProduction: kReleaseMode,
      esewaClientId: 'JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R',
      esewaSecretId: 'BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==',
    );
  }
}
