import 'package:flutter/foundation.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../core/index.dart';

/// The Apple boundary — the only place in the app that talks to the native
/// Sign in with Apple SDK.
///
/// Like [GoogleSignInService] it produces exactly one thing: the Apple
/// **identity token** that `POST /api/auth/sign-in/social` needs. Better Auth
/// verifies it server-side against Apple's public keys and answers with a
/// session, so the app never performs a browser OAuth redirect.
///
/// The backend must be configured with `appBundleIdentifier:
/// 'com.coursefisher.app'` on its Apple provider. A native token's `aud` claim
/// is the **app bundle id**, not the web Services ID, so a backend configured
/// only for the web client rejects every mobile sign-in with
/// `JWTClaimValidationFailed: unexpected "aud" claim value`.
abstract interface class AppleSignInService {
  /// Presents the native Sign in with Apple sheet.
  ///
  /// Returns the identity token on success, or `null` when the user dismisses
  /// the sheet — a normal outcome, not an error. Throws a
  /// [PreconditionException] when the capability is missing or the device
  /// cannot offer the flow, so the caller's `mapErrorToFailure` turns it into a
  /// readable [Failure].
  Future<String?> signIn();
}

class AppleSignInServiceImpl implements AppleSignInService {
  const AppleSignInServiceImpl();

  /// Apple-only by design. Android/web would need a Services ID plus a
  /// round-trip through a hosted redirect URL, and the sign-in row already
  /// hides the Apple tile off Apple platforms — so reaching here elsewhere is a
  /// wiring mistake worth saying out loud rather than a flow to half-support.
  static bool get _isApplePlatform =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  Future<String?> signIn() async {
    if (!_isApplePlatform) {
      throw const PreconditionException(
        'Sign in with Apple is only available on iOS and macOS.',
      );
    }

    if (!await SignInWithApple.isAvailable()) {
      throw const PreconditionException(
        'Sign in with Apple is not available on this device. It needs iOS 13 '
        'or later with an Apple Account signed in.',
      );
    }

    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        // `fullName` is requested even though the backend cannot accept a name
        // today (see the gap noted in `displayNameOf`): Apple releases the name
        // on the FIRST authorization only, so a build that never asks can never
        // be fixed retroactively for users who already signed in.
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        // No nonce, on purpose. Better Auth only validates `nonce` when the
        // request supplies one, and Apple embeds the SHA-256 of what we pass —
        // sending the raw value back is the classic way to fail verification
        // for no gain. The token is still verified against Apple's public keys
        // and our bundle id server-side.
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      // A dismissed sheet is the one case the caller treats as "no token".
      if (e.code == AuthorizationErrorCode.canceled) return null;
      // Everything else carries a real diagnosis — keep it rather than
      // flattening it to a generic failure. A missing Sign in with Apple
      // capability on the provisioning profile lands here as `failed`/`unknown`.
      throw PreconditionException(
        'Apple sign-in failed (${e.code.name}): ${e.message}',
      );
    } on SignInWithAppleException catch (e) {
      // `not-supported`, malformed credentials, and anything the plugin could
      // not classify. Never a cancellation, so never swallowed.
      throw PreconditionException('Apple sign-in failed: $e');
    }

    final token = credential.identityToken;
    if (token == null || token.isEmpty) {
      throw const PreconditionException(
        'Apple returned no identity token. Check that the Sign in with Apple '
        'capability is enabled for this bundle id in the Apple Developer '
        'portal and in Runner.entitlements.',
      );
    }

    // Apple sends the name on the first authorization and never again, while
    // Better Auth's `/sign-in/social` body has nowhere to put it (it accepts
    // only `provider` and `idToken`), and `PATCH /students/me` takes only
    // phoneNumber/bio. So this is logged rather than used — the moment the
    // backend accepts a name, this is the value to forward. See CLAUDE.md §7c.
    final name = displayNameOf(credential);
    if (name != null) {
      AppLogger.i(
        'Apple returned a one-time display name ("$name") that the backend '
        'cannot currently accept.',
        name: 'AUTH',
      );
    }

    return token;
  }

  /// Joins Apple's split name into one display name, or `null` when Apple sent
  /// neither half — which is every sign-in after the first.
  @visibleForTesting
  static String? displayNameOf(AuthorizationCredentialAppleID credential) {
    final parts = [
      credential.givenName,
      credential.familyName,
    ].whereType<String>().map((p) => p.trim()).where((p) => p.isNotEmpty);
    return parts.isEmpty ? null : parts.join(' ');
  }
}
