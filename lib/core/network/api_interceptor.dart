import 'package:dio/dio.dart';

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

  /// Endpoints where a 401/403 is an answer about the *submitted credentials*,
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

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final token = response.headers.value('set-auth-token');
    if (token != null && token.isNotEmpty) {
      _tokens.write(token);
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

    if ((status == 401 || status == 403) &&
        sentToken &&
        !_isCredentialEndpoint(path)) {
      // Fire-and-forget: the error still propagates to the caller as a
      // Failure, while the session teardown happens alongside it.
      onUnauthorized?.call();
    }

    handler.next(err);
  }
}
