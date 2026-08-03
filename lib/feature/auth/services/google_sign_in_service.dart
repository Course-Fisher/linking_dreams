import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../config/env/index.dart';
import '../../../core/index.dart';

/// What the native picker hands back for
/// `POST /api/auth/sign-in/social`, which sends them as
/// `idToken: { token, accessToken? }`.
class GoogleCredentials {
  const GoogleCredentials({required this.idToken, this.accessToken});

  /// The signed ID token Better Auth verifies against its own client id. This
  /// is the credential that actually authenticates the user.
  final String idToken;

  /// The OAuth access token, when one can be obtained without extra UI.
  ///
  /// Null is normal and not an error: under google_sign_in 7.x an access token
  /// comes from the *authorization* client, which is separate from
  /// authentication and may decline to issue one silently. The ID token alone
  /// is enough to sign in.
  final String? accessToken;
}

/// The Google boundary — the only place in the app that talks to the native
/// Google Sign-In SDK.
///
/// It produces the credentials that `POST /api/auth/sign-in/social` needs.
/// Better Auth verifies the ID token server-side against its own client id and
/// answers with a session, so the mobile app never performs a browser OAuth
/// redirect.
abstract interface class GoogleSignInService {
  /// Runs the interactive Google account picker.
  ///
  /// Returns the credentials on success, or `null` when the user dismisses the
  /// picker — a normal outcome, not an error. Throws a [PreconditionException]
  /// when the SDK is misconfigured, so the caller's `mapErrorToFailure` turns
  /// it into a readable [Failure].
  Future<GoogleCredentials?> signIn();

  /// Clears the native Google session. Without this the SDK silently reuses the
  /// last account, so a signed-out user never gets the picker back.
  Future<void> signOut();
}

class GoogleSignInServiceImpl implements GoogleSignInService {
  GoogleSignInServiceImpl({GoogleSignIn? signIn})
    : _signIn = signIn ?? GoogleSignIn.instance;

  final GoogleSignIn _signIn;

  /// The SDK requires `initialize` to run exactly once, and to have completed,
  /// before any other call. Caching the future (rather than a bool) means
  /// concurrent callers await the same initialisation instead of racing.
  Future<void>? _initialization;

  Future<void> _ensureInitialized() {
    return _initialization ??= () {
      _assertSameGoogleProject();
      return _signIn.initialize(
        // Android ignores this; iOS/macOS fall back to Info.plist when null.
        clientId: AppConfig.instance.googleIosClientId,
        // The web client id. This becomes the token's `aud`, and it must equal
        // the backend's Better Auth Google client id or the server rejects it.
        serverClientId: AppConfig.instance.googleServerClientId,
      );
    }();
  }

  /// Debug-only guard against the single most common Google Sign-In
  /// misconfiguration: [AppConfig.googleServerClientId] belonging to a
  /// *different* Google Cloud project than the app itself.
  ///
  /// An OAuth client id is `<projectNumber>-<hash>.apps.googleusercontent.com`,
  /// and the Firebase sender id is that same project number. Google will only
  /// mint an ID token whose `aud` lives in the project that contains this app's
  /// Android/iOS OAuth client — so when the two numbers disagree, sign-in fails
  /// with a vague "no ID token" long before the backend is ever reached.
  void _assertSameGoogleProject() {
    if (!kDebugMode) return;
    try {
      if (Firebase.apps.isEmpty) return;
      final appProject = Firebase.app().options.messagingSenderId;
      final serverProject = AppConfig.instance.googleServerClientId
          .split('-')
          .first;
      if (appProject.isEmpty || serverProject.isEmpty) return;
      if (appProject == serverProject) return;

      AppLogger.e(
        'Google project MISMATCH — sign-in cannot work.\n'
        '  app (google-services.json / GoogleService-Info.plist): $appProject\n'
        '  AppConfig.googleServerClientId:                        $serverProject\n'
        'The server client id must be a Web OAuth client in the SAME project '
        'as this app, and that project needs an Android client (with this '
        "build's SHA-1) and an iOS client.",
        name: 'GOOGLE',
      );
    } catch (_) {
      // Diagnostics must never break sign-in.
    }
  }

  /// Whether a `canceled` result really means "the user dismissed the sheet".
  ///
  /// Android's Credential Manager reports a *configuration* failure with the
  /// same `canceled` code it uses for a genuine dismissal — e.g.
  /// `[16] Account reauth failed.`, which is what a missing Android OAuth
  /// client (no matching SHA-1) produces. Returning null for those made a
  /// broken setup look exactly like a tap-away: no error, no log, no request.
  ///
  /// A real dismissal carries no detail, or says so in words. Anything else —
  /// notably a `[status code]` prefix from Play services — is a genuine
  /// failure and must reach the user.
  static bool _isUserDismissal(String? description) {
    if (description == null || description.trim().isEmpty) return true;
    final d = description.toLowerCase();
    if (d.startsWith('[')) return false; // "[16] Account reauth failed."
    return d.contains('cancel') || d.contains('dismiss');
  }

  /// Scopes granted implicitly at authentication, so asking for an access
  /// token for exactly these never triggers a second consent prompt.
  static const List<String> _basicScopes = <String>['email', 'profile'];

  @override
  Future<GoogleCredentials?> signIn() async {
    AppLogger.i('signIn(): initializing…', name: 'GOOGLE');
    try {
      await _ensureInitialized();
    } catch (e) {
      // A failed `initialize` would otherwise be cached and re-thrown forever
      // (see [_initialization]); clear it so a retry can actually retry.
      _initialization = null;
      AppLogger.e('initialize() FAILED: $e', name: 'GOOGLE');
      throw PreconditionException('Google sign-in setup failed: $e');
    }

    if (!_signIn.supportsAuthenticate()) {
      AppLogger.e('supportsAuthenticate() == false', name: 'GOOGLE');
      throw const PreconditionException(
        'Google sign-in is not supported on this device.',
      );
    }

    AppLogger.i('authenticate(): opening the picker…', name: 'GOOGLE');
    final GoogleSignInAccount account;
    try {
      account = await _signIn.authenticate();
    } on GoogleSignInException catch (e) {
      // Log *every* outcome, cancellation included. Credential Manager reports
      // a configuration problem the same way it reports a dismissed sheet — as
      // `canceled` — so a silent return here is indistinguishable from a real
      // config failure unless the reason is written down. If this logs
      // `canceled` without the user tapping anything, the account picker never
      // actually opened: the usual cause is that no Android OAuth client with
      // this build's SHA-1 exists in the project (see _assertSameGoogleProject).
      AppLogger.e(
        'authenticate() FAILED [${e.code.name}]: ${e.description ?? 'no detail'}',
        name: 'GOOGLE',
      );
      if (e.code == GoogleSignInExceptionCode.canceled &&
          _isUserDismissal(e.description)) {
        return null;
      }
      // Everything else carries a real diagnosis — keep it rather than
      // flattening it to a generic failure. A misconfigured OAuth client
      // (wrong SHA-1, missing Android client) lands here.
      throw PreconditionException(
        'Google sign-in failed (${e.code.name}): ${e.description ?? 'no detail'}',
      );
    } catch (e) {
      AppLogger.e('authenticate() threw a non-SDK error: $e', name: 'GOOGLE');
      rethrow;
    }

    AppLogger.i('authenticate() OK for ${account.email}', name: 'GOOGLE');

    final token = account.authentication.idToken;
    if (token == null || token.isEmpty) {
      // Signed in, but no ID token: in practice serverClientId isn't a valid
      // *web* OAuth client in the same project as this app's mobile client.
      AppLogger.e(
        'No ID token returned — serverClientId is not a Web OAuth client in '
        'this app\'s Google project.',
        name: 'GOOGLE',
      );
      throw const PreconditionException(
        'Google returned no ID token. Check that the server client id is a web '
        'OAuth client in the same Google Cloud project as this app.',
      );
    }
    // Best-effort access token to accompany the ID token. `authorizationForScopes`
    // returns what's already granted and never shows UI — it yields null rather
    // than prompting, which is why this can't interrupt the sign-in. Sign-in
    // does not depend on it, so a null or a throw is logged and moved past.
    String? accessToken;
    try {
      final authorization = await account.authorizationClient
          .authorizationForScopes(_basicScopes);
      accessToken = authorization?.accessToken;
    } catch (e) {
      AppLogger.e(
        'authorizationForScopes() failed (ignored): $e',
        name: 'GOOGLE',
      );
    }

    AppLogger.i(
      'ID token acquired (${token.length} chars), '
      'accessToken ${accessToken == null ? 'absent' : 'present'} '
      '— POSTing sign-in/social',
      name: 'GOOGLE',
    );
    return GoogleCredentials(idToken: token, accessToken: accessToken);
  }

  @override
  Future<void> signOut() async {
    try {
      await _ensureInitialized();
      await _signIn.signOut();
    } catch (_) {
      // Best-effort: the app's own token is cleared either way, so a failure
      // here must never keep the user signed in.
    }
  }
}
