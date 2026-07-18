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

  /// The **web** OAuth client id (Google Cloud project `coursefisher`). Passed to
  /// the native Google Sign-In SDK as `serverClientId` so the returned ID token
  /// is minted for the backend's audience — Better Auth verifies it against this
  /// same id. Public by design; the matching client *secret* lives only on the
  /// server (Better Auth's Google provider) and is never shipped in the app.
  final String googleServerClientId;

  /// The **iOS** OAuth client id from the same Google Cloud project. Null until
  /// an iOS client is created: iOS then falls back to reading `GIDClientID` from
  /// `Info.plist`, and sign-in fails there until one of the two is set. Android
  /// ignores this entirely — it identifies the app by package name + SHA-1.
  final String? googleIosClientId;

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
  /// that must never throw on a missing config (e.g. [AppLogger] in tests or
  /// during early startup).
  static AppConfig? get maybeInstance => _instance;

  static void init() {
    _instance = const AppConfig._(
      baseUrl: 'https://linking-dreams-backend.onrender.com',
      connectTimeout: Duration(seconds: 60),
      receiveTimeout: Duration(seconds: 60),
      enableLogging: kDebugMode,
      // The `coursefisher` web client, whose redirect URIs point at `baseUrl` —
      // i.e. the client the backend's Better Auth Google provider is configured
      // with. Sign-in only works while this matches the server's client id.
      googleServerClientId:
          '135537113025-gpv7c5mpoas492r2nv2ftau87n3pm7tq.apps.googleusercontent.com',
      googleIosClientId: null,
      isProduction: kReleaseMode,
      esewaClientId: 'JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R',
      esewaSecretId: 'BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==',
    );
  }
}
