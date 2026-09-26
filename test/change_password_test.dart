// `POST /api/auth/change-password` with `revokeOtherSessions: true` revokes
// **every** session the user has — this device's included — and mints a
// replacement. On mobile there is no cookie jar to absorb that: if the new
// token doesn't reach `TokenStorage`, the session dies silently and the next
// request 401s the user out of a password change that actually succeeded.
//
// These tests pin the three ways the replacement can (or can't) arrive.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/index.dart';
import 'package:course_fisher/feature/auth/models/index.dart';
import 'package:course_fisher/feature/auth/services/apple_sign_in_service.dart';
import 'package:course_fisher/feature/auth/services/auth_service_impl.dart';
import 'package:course_fisher/feature/auth/services/google_sign_in_service.dart';

/// Answers requests from a canned map of `path -> response`, so a test can
/// script both the change-password call and the get-session probe behind it.
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.responses);

  final Map<String, ResponseBody> responses;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final response = responses[options.path];
    if (response == null) {
      throw DioException(requestOptions: options, message: 'unstubbed');
    }
    return response;
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(
  Map<String, dynamic> body, {
  int statusCode = 200,
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );
}

class _NoopGoogle implements GoogleSignInService {
  @override
  Future<String?> signIn() async => null;

  @override
  Future<void> signOut() async {}
}

class _NoopApple implements AppleSignInService {
  @override
  Future<String?> signIn() async => null;
}

const _user = {'id': 'u_1', 'email': 'a@b.com', 'name': 'Alisha'};

void main() {
  setUpAll(AppConfig.init);

  late InMemoryTokenStorage tokens;

  /// Builds the service over a Dio that carries the real [ApiInterceptor] —
  /// the `set-auth-token` capture under test lives there, not in the service.
  (AuthServiceImpl, _StubAdapter) buildService(
    Map<String, ResponseBody> responses,
  ) {
    final adapter = _StubAdapter(responses);
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = adapter
      ..interceptors.add(ApiInterceptor(tokens));
    return (
      AuthServiceImpl(ApiClient(dio: dio), tokens, _NoopGoogle(), _NoopApple()),
      adapter,
    );
  }

  setUp(() async {
    tokens = InMemoryTokenStorage();
    await tokens.write('old-token');
  });

  group('AuthServiceImpl.changePassword', () {
    test('adopts the rotated token from the set-auth-token header', () async {
      final (service, _) = buildService({
        ApiEndpoints.changePassword: _json(
          {'token': 'body-token', 'user': _user},
          headers: {
            'set-auth-token': ['header-token'],
          },
        ),
      });

      final result = await service.changePassword(
        const ChangePasswordRequest(
          currentPassword: 'old-pass-1',
          newPassword: 'new-pass-1',
        ),
      );

      expect(result.dataOrNull, PasswordChangeOutcome.sessionKept);
      // The header copy must win: Better Auth's bearer plugin can send a signed
      // variant there that the raw body token would clobber.
      expect(await tokens.read(), 'header-token');
    });

    test('falls back to the body token when no header is sent', () async {
      final (service, _) = buildService({
        ApiEndpoints.changePassword: _json({
          'token': 'body-token',
          'user': _user,
        }),
      });

      final result = await service.changePassword(
        const ChangePasswordRequest(
          currentPassword: 'old-pass-1',
          newPassword: 'new-pass-1',
        ),
      );

      expect(result.dataOrNull, PasswordChangeOutcome.sessionKept);
      expect(await tokens.read(), 'body-token');
    });

    test('reports sessionEnded when the probe finds no session', () async {
      // No replacement token anywhere, and `get-session` answers 200-with-no-user
      // — Better Auth's way of saying the bearer token maps to nothing.
      final (service, adapter) = buildService({
        ApiEndpoints.changePassword: _json({'user': _user}),
        ApiEndpoints.getSession: _json(const {}),
      });

      final result = await service.changePassword(
        const ChangePasswordRequest(
          currentPassword: 'old-pass-1',
          newPassword: 'new-pass-1',
        ),
      );

      expect(result.dataOrNull, PasswordChangeOutcome.sessionEnded);
      expect(adapter.requests.map((r) => r.path), [
        ApiEndpoints.changePassword,
        ApiEndpoints.getSession,
      ]);
    });

    test('keeps the session when the probe still resolves a user', () async {
      // Same missing-token response, but the token is demonstrably alive — so
      // the user must NOT be pushed back to the login screen.
      final (service, _) = buildService({
        ApiEndpoints.changePassword: _json({'user': _user}),
        ApiEndpoints.getSession: _json({'user': _user}),
      });

      final result = await service.changePassword(
        const ChangePasswordRequest(
          currentPassword: 'old-pass-1',
          newPassword: 'new-pass-1',
        ),
      );

      expect(result.dataOrNull, PasswordChangeOutcome.sessionKept);
      expect(await tokens.read(), 'old-token');
    });

    test('never probes when other sessions were not revoked', () async {
      final (service, adapter) = buildService({
        ApiEndpoints.changePassword: _json({'user': _user}),
      });

      final result = await service.changePassword(
        const ChangePasswordRequest(
          currentPassword: 'old-pass-1',
          newPassword: 'new-pass-1',
          revokeOtherSessions: false,
        ),
      );

      expect(result.dataOrNull, PasswordChangeOutcome.sessionKept);
      expect(adapter.requests.map((r) => r.path), [
        ApiEndpoints.changePassword,
      ]);
    });

    test('leaves the stored token alone when the change is rejected', () async {
      final (service, _) = buildService({
        ApiEndpoints.changePassword: _json({
          'code': 'INVALID_PASSWORD',
          'message': 'Invalid password',
        }, statusCode: 400),
      });

      final result = await service.changePassword(
        const ChangePasswordRequest(
          currentPassword: 'wrong-pass',
          newPassword: 'new-pass-1',
        ),
      );

      expect(result.isFailure, isTrue);
      expect(await tokens.read(), 'old-token');
    });

    test('sends exactly the documented body', () async {
      final (service, adapter) = buildService({
        ApiEndpoints.changePassword: _json({'token': 't', 'user': _user}),
      });

      await service.changePassword(
        const ChangePasswordRequest(
          currentPassword: 'old-pass-1',
          newPassword: 'new-pass-1',
        ),
      );

      final sent = adapter.requests.single.data;
      expect(sent is String ? jsonDecode(sent) : sent, {
        'currentPassword': 'old-pass-1',
        'newPassword': 'new-pass-1',
        'revokeOtherSessions': true,
      });
    });
  });

  group('describeChangePasswordFailure', () {
    test('points a wrong current password at its own field', () {
      final rejection = describeChangePasswordFailure(
        const Failure.server(
          statusCode: 400,
          message: 'Invalid password',
          code: 'INVALID_PASSWORD',
        ),
      );

      expect(rejection.field, ChangePasswordField.currentPassword);
      expect(rejection.message, contains('incorrect'));
    });

    test('explains a Google-only account', () {
      final rejection = describeChangePasswordFailure(
        const Failure.server(
          statusCode: 400,
          message: 'User does not have a password',
        ),
      );

      expect(rejection.field, isNull);
      expect(rejection.message, contains('Google'));
    });

    test('falls through to the generic message', () {
      final rejection = describeChangePasswordFailure(const Failure.network());

      expect(rejection.field, isNull);
      expect(rejection.message, const Failure.network().displayMessage);
    });
  });
}
