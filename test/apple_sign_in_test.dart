import 'dart:convert';

import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/auth_cubit.dart';
import 'package:course_fisher/feature/auth/cubit/auth_form_status.dart';
import 'package:course_fisher/feature/auth/cubit/login_cubit.dart';
import 'package:course_fisher/feature/auth/models/index.dart';
import 'package:course_fisher/feature/auth/services/index.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Apple sign-in, pinned at the two places it is easy to get silently wrong:
/// the wire format Better Auth accepts, and the provider routing in
/// [LoginCubit] — where Apple used to be rejected outright.
void main() {
  const idToken = 'header.payload.signature';

  group('SocialSignInRequest for Apple', () {
    test('nests idToken the way Better Auth expects', () {
      final json = const SocialSignInRequest(
        provider: 'apple',
        idToken: idToken,
      ).toJson();

      expect(json, {
        'provider': 'apple',
        'idToken': {'token': idToken},
      });
      expect(
        jsonEncode(json),
        '{"provider":"apple","idToken":{"token":"$idToken"}}',
      );
    });

    test('sends no nonce', () {
      // Deliberate: Apple embeds the SHA-256 of any nonce we pass, so echoing
      // the raw value back is a guaranteed verification failure. Better Auth
      // only checks `nonce` when the request carries one.
      final json = const SocialSignInRequest(
        provider: 'apple',
        idToken: idToken,
      ).toJson();
      expect((json['idToken'] as Map).containsKey('nonce'), isFalse);
    });
  });

  group('AppleSignInServiceImpl.displayNameOf', () {
    AuthorizationCredentialAppleID credential({String? given, String? family}) {
      return AuthorizationCredentialAppleID(
        userIdentifier: 'u_1',
        givenName: given,
        familyName: family,
        authorizationCode: 'code',
        email: 'a@b.com',
        identityToken: idToken,
        state: null,
      );
    }

    test(
      'joins both halves of the name Apple sends on first authorization',
      () {
        expect(
          AppleSignInServiceImpl.displayNameOf(
            credential(given: 'Alisha', family: 'Shrestha'),
          ),
          'Alisha Shrestha',
        );
      },
    );

    test('keeps whichever half is present', () {
      expect(
        AppleSignInServiceImpl.displayNameOf(credential(given: 'Alisha')),
        'Alisha',
      );
    });

    test('is null on every sign-in after the first', () {
      // Apple stops sending the name entirely, and also sends empty strings
      // when the user hides it — neither should become a blank display name.
      expect(AppleSignInServiceImpl.displayNameOf(credential()), isNull);
      expect(
        AppleSignInServiceImpl.displayNameOf(credential(given: '  ')),
        isNull,
      );
    });
  });

  group('LoginCubit.signInWithProvider', () {
    late _FakeAuthService service;
    late LoginCubit cubit;

    setUp(() {
      service = _FakeAuthService();
      cubit = LoginCubit(service, AuthCubit(service, InMemoryAuthUserCache()));
    });

    tearDown(() => cubit.close());

    test('routes apple to signInWithApple, not Google', () async {
      await cubit.signInWithProvider('apple');

      expect(service.calls, ['apple']);
      expect(cubit.state.status, AuthFormStatus.success);
    });

    test('routes google to signInWithGoogle', () async {
      await cubit.signInWithProvider('google');

      expect(service.calls, ['google']);
      expect(cubit.state.status, AuthFormStatus.success);
    });

    test('marks apple as the pending provider so its tile spins', () async {
      final pending = <String?>[];
      final sub = cubit.stream.listen((s) => pending.add(s.pendingProvider));

      await cubit.signInWithProvider('apple');
      await sub.cancel();

      expect(pending.first, 'apple');
    });

    test('a dismissed Apple sheet drops back to idle, not an error', () async {
      service.appleResult = const Result.failure(
        CancelledFailure('Apple sign-in was cancelled.'),
      );

      await cubit.signInWithProvider('apple');

      expect(cubit.state.status, AuthFormStatus.idle);
      expect(cubit.state.failure, isNull);
    });

    test('a real Apple failure surfaces', () async {
      service.appleResult = const Result.failure(
        Failure.unknown('Apple sign-in failed (failed): no message provided'),
      );

      await cubit.signInWithProvider('apple');

      expect(cubit.state.status, AuthFormStatus.failure);
      expect(cubit.state.failure, isNotNull);
    });

    test('an unwired provider is still refused', () async {
      await cubit.signInWithProvider('facebook');

      expect(service.calls, isEmpty);
      expect(cubit.state.status, AuthFormStatus.failure);
    });
  });
}

class _FakeAuthService implements AuthService {
  final calls = <String>[];

  Result<AuthSession>? appleResult;

  static const _user = AuthUser(id: 'u_1', email: 'a@b.com', name: 'Alisha');
  static const _session = AuthSession(token: 'session-token', user: _user);

  @override
  Future<Result<AuthSession>> signInWithApple() async {
    calls.add('apple');
    return appleResult ?? const Result.success(_session);
  }

  @override
  Future<Result<AuthSession>> signInWithGoogle() async {
    calls.add('google');
    return const Result.success(_session);
  }

  // `_resolve` hands the session to AuthCubit, which immediately re-reads it.
  // Answering those keeps the success path from throwing past the assertion.
  @override
  Future<String?> readToken() async => _session.token;

  @override
  Future<Result<AuthUser>> currentUser() async => const Result.success(_user);

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
