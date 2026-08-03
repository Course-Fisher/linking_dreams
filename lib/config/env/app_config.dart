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
      // Minutes, not the usual 30s: the backend runs on a Render instance
      // that sleeps when idle, and a cold start can take well over a minute
      // before it answers the first request. A shorter deadline just turns
      // every first-launch-of-the-day into a wall of timeout errors.
      connectTimeout: Duration(minutes: 3),
      receiveTimeout: Duration(minutes: 3),
      enableLogging: kDebugMode,
      // The "My Backend Server" **Web** OAuth client of the `course-fisher-2f8f2`
      // project — i.e. the client the backend's Better Auth Google provider is
      // configured with. Two constraints, and sign-in breaks if either slips:
      //  - it must match the server's client id, or Better Auth rejects the token;
      //  - its project number (the part before the `-`) must match the app's own
      //    project (see google-services.json / GoogleService-Info.plist), or
      //    Google never mints an ID token in the first place.
      // `GoogleSignInServiceImpl._assertSameGoogleProject` checks the second in
      // debug builds. A previous value here pointed at project 135537113025,
      // which is why Google sign-in failed before it ever reached the backend.
      googleServerClientId:
          '881310562687-siba9pf8gv23msm1ob5hmmhkl8026aka.apps.googleusercontent.com',
      googleIosClientId: null,
      isProduction: kReleaseMode,
      esewaClientId: 'JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R',
      esewaSecretId: 'BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==',
    );
  }
}
