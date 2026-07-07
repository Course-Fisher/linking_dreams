import 'package:dio/dio.dart';

/// Injects auth headers into every request.
///
/// [tokenProvider] is a callback so this interceptor does not depend on any
/// particular storage implementation — wire it up in the DI layer. Request /
/// response logging is handled separately by `PrettyDioLogger`.
class ApiInterceptor extends Interceptor {
  ApiInterceptor({this.tokenProvider});

  final Future<String?> Function()? tokenProvider;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await tokenProvider?.call();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}
