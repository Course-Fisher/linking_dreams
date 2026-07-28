import 'package:dio/dio.dart';

import '../utils/logger.dart';
import 'token_storage.dart';

class ApiInterceptor extends Interceptor {
  ApiInterceptor(this._tokens, {this.onUnauthorized});

  final TokenStorage _tokens;

  /// Invoked when the server rejects our bearer token on a *session-protected*
  /// endpoint. Wired to `AuthCubit.onSessionExpired` in the service locator.
  ///
  /// Without this, only `get-session` could detect a dead session, so a user
  /// whose token was revoked server-side would keep browsing a signed-in shell
  /// where every request quietly fails.
  final Future<void> Function()? onUnauthorized;

  /// Endpoints where a 401 is an answer about the *submitted credentials*,
  /// not about our stored session — wrong password, unverified email, bad OTP.
  /// Signing the user out on these would be nonsense (they aren't signed in),
  /// and would wipe the token of whoever *is*.
  static bool _isCredentialEndpoint(String path) {
    return path.contains('/api/auth/sign-in') ||
        path.contains('/api/auth/sign-up') ||
        path.contains('/api/auth/email-otp') ||
        path.contains('/api/auth/forget-password') ||
        path.contains('/api/auth/reset-password');
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final token = await _tokens.read();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
      handler.next(options);
    } catch (e) {
      // A throwing token store (e.g. flutter_secure_storage PlatformException)
      // must not leave the request hanging: reject so it becomes a Failure.
      handler.reject(
        DioException(
          requestOptions: options,
          error: e,
          type: DioExceptionType.unknown,
        ),
      );
    }
  }

  // `async` on a `void` override is deliberate and legal: it lets the token
  // reach disk before the response is handed on.
  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final token = response.headers.value('set-auth-token');
    if (token != null && token.isNotEmpty) {
      // MUST be awaited. `TokenStorage.write` sets its in-memory copy
      // synchronously but persists asynchronously, so firing this off unawaited
      // leaves every in-process request working off the cached value while the
      // encrypted write races login navigation — and any error it throws lands
      // in the zone unobserved. The result is a session that works perfectly
      // until the process dies, then vanishes: signed in warm, signed out cold.
      try {
        await _tokens.write(token);
        AppLogger.i(
          'Captured set-auth-token from ${response.requestOptions.path}',
          name: 'AUTH',
        );
      } catch (e) {
        AppLogger.e('Failed to persist set-auth-token: $e', name: 'AUTH');
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final status = err.response?.statusCode;
    final path = err.requestOptions.path;

    // Only a token we actually sent can be rejected: an anonymous request that
    // 401s says nothing about the stored session.
    final sentToken =
        err.requestOptions.headers.containsKey('Authorization');

    // 401 only — deliberately *not* 403. A 401 means the token itself was
    // rejected ("we don't know who you are"), which is a dead session. A 403
    // means the token was accepted and the *user* lacks permission for this
    // particular resource — a premium-gated course, an instructor-only route.
    // Signing out on 403 logs a perfectly valid session out for browsing to a
    // page they simply aren't entitled to.
    if (status == 401 && sentToken && !_isCredentialEndpoint(path)) {
      // Fire-and-forget: the error still propagates to the caller as a
      // Failure, while the session teardown happens alongside it.
      onUnauthorized?.call();
    }

    handler.next(err);
  }
}
