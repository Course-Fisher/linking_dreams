import 'package:google_sign_in/google_sign_in.dart';

import '../../../config/env/index.dart';
import '../../../core/index.dart';

/// The Google boundary — the only place in the app that talks to the native
/// Google Sign-In SDK.
///
/// It produces one thing: the Google **ID token** that
/// `POST /api/auth/sign-in/social` needs. Better Auth verifies that token
/// server-side against its own client id and answers with a session, so the
/// mobile app never performs a browser OAuth redirect.
abstract interface class GoogleSignInService {
  /// Runs the interactive Google account picker.
  ///
  /// Returns the ID token on success, or `null` when the user dismisses the
  /// picker — a normal outcome, not an error. Throws a [PreconditionException]
  /// when the SDK is misconfigured, so the caller's `mapErrorToFailure` turns
  /// it into a readable [Failure].
  Future<String?> signIn();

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
    return _initialization ??= _signIn.initialize(
      // Android ignores this; iOS/macOS fall back to Info.plist when null.
      clientId: AppConfig.instance.googleIosClientId,
      // The web client id. This becomes the token's `aud`, and it must equal
      // the backend's Better Auth Google client id or the server rejects it.
      serverClientId: AppConfig.instance.googleServerClientId,
    );
  }

  @override
  Future<String?> signIn() async {
    await _ensureInitialized();

    if (!_signIn.supportsAuthenticate()) {
      throw const PreconditionException(
        'Google sign-in is not supported on this device.',
      );
    }

    final GoogleSignInAccount account;
    try {
      account = await _signIn.authenticate();
    } on GoogleSignInException catch (e) {
      // A dismissed picker is the one case the caller treats as "no token".
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      // Everything else carries a real diagnosis — keep it rather than
      // flattening it to a generic failure. A misconfigured OAuth client
      // (wrong SHA-1, missing Android client) lands here.
      throw PreconditionException(
        'Google sign-in failed (${e.code.name}): ${e.description ?? 'no detail'}',
      );
    }

    final token = account.authentication.idToken;
    if (token == null || token.isEmpty) {
      // Signed in, but no ID token: in practice serverClientId isn't a valid
      // *web* OAuth client in the same project as this app's mobile client.
      throw const PreconditionException(
        'Google returned no ID token. Check that the server client id is a web '
        'OAuth client in the same Google Cloud project as this app.',
      );
    }
    return token;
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
