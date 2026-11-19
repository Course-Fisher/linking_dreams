import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/models/index.dart';
import 'package:course_fisher/feature/auth/services/google_sign_in_service.dart';

/// The exact body Better Auth's `POST /api/auth/sign-in/social` accepts for a
/// native Google sign-in. Pinned here because the nesting is easy to get wrong:
/// a bare `idToken: "<jwt>"` string is silently treated as *no* credential, and
/// the server answers with a browser-redirect payload instead of a session.
void main() {
  const idToken = 'header.payload.signature';

  group('SocialSignInRequest', () {
    test('serialises provider + nested idToken exactly as the API expects', () {
      final json = const SocialSignInRequest(
        provider: 'google',
        idToken: idToken,
      ).toJson();

      expect(json, {
        'provider': 'google',
        'idToken': {'token': idToken},
      });
      // Guards the wire format itself, not just the map's shape.
      expect(
        jsonEncode(json),
        '{"provider":"google","idToken":{"token":"$idToken"}}',
      );
    });

    test('omits idToken entirely when there is no token', () {
      // This is the pre-fix behaviour: without a token the key vanishes and the
      // request degrades into a redirect-flow start.
      expect(const SocialSignInRequest(provider: 'google').toJson(), {
        'provider': 'google',
      });
    });
  });

  group('AuthSession.fromJson', () {
    test('parses a real session', () {
      final session = AuthSession.fromJson(const {
        'token': 'session-token',
        'user': {'id': 'u_1', 'email': 'a@b.com', 'name': 'Alisha'},
      });

      expect(session.token, 'session-token');
      expect(session.user.id, 'u_1');
    });

    test('rejects a redirect payload instead of faking a session', () {
      // The response a token-less social sign-in provokes. Parsing this as a
      // session is what would send a signed-out user to the home screen.
      expect(
        () => AuthSession.fromJson(const {
          'url': 'https://accounts.google.com/o/oauth2/auth?client_id=...',
          'redirect': true,
        }),
        throwsA(isA<ParseException>()),
      );
    });

    test('rejects a body that describes no user', () {
      expect(
        () => AuthSession.fromJson(const {'status': true}),
        throwsA(isA<ParseException>()),
      );
    });
  });

  group('GoogleSignInServiceImpl.looksLikeMisconfiguration', () {
    // Credential Manager reports a missing Android OAuth client (wrong
    // package + SHA-1, e.g. a Play-signed build never registered) with the
    // same "canceled" code as a user dismissing the picker. These strings are
    // what the plugin passes through as the description.
    test('flags the status codes that mean the OAuth client is missing', () {
      expect(
        GoogleSignInServiceImpl.looksLikeMisconfiguration(
          '[16] Account reauth failed.',
        ),
        isTrue,
      );
      expect(
        GoogleSignInServiceImpl.looksLikeMisconfiguration(
          '[28444] Developer console is not set up correctly.',
        ),
        isTrue,
      );
    });

    test('leaves a real user dismissal as a cancel', () {
      expect(
        GoogleSignInServiceImpl.looksLikeMisconfiguration(
          '[16] Cancelled by user.',
        ),
        isFalse,
      );
      expect(
        GoogleSignInServiceImpl.looksLikeMisconfiguration(
          'activity is cancelled by the user.',
        ),
        isFalse,
      );
      expect(GoogleSignInServiceImpl.looksLikeMisconfiguration(null), isFalse);
    });
  });
}
