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
    final token = await _tokens.read();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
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
