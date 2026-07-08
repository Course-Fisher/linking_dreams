import 'package:dio/dio.dart';

import 'token_storage.dart';

class ApiInterceptor extends Interceptor {
  ApiInterceptor(this._tokens);

  final TokenStorage _tokens;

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
}
