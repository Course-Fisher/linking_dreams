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
      baseUrl: 'https://api.coursefisher.com',
      connectTimeout: Duration(minutes: 3),
      receiveTimeout: Duration(minutes: 3),
      enableLogging: kDebugMode,
      googleServerClientId:
          '881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com',
      // The iOS OAuth client, in the same Google Cloud project as the web one
      // above (course-fisher-2f8f2). Android ignores this and authenticates
      // against `googleServerClientId` through Credential Manager; iOS has no
      // such path and needs a client of its own, so until this existed every
      // iPhone build — debug and App Store alike — failed with "No active
      // configuration. Make sure GIDClientID is set in Info.plist." while
      // Android kept working. The matching REVERSED_CLIENT_ID is registered as
      // a URL scheme in ios/Runner/Info.plist; the OAuth callback has nowhere
      // to land without it.
      googleIosClientId:
          '881310562687-bumq0nldhp6sa21bnuiasgtcdn84gqr0.apps.googleusercontent.com',
      isProduction: kReleaseMode,
      esewaClientId: 'JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R',
      esewaSecretId: 'BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==',
    );
  }
}
