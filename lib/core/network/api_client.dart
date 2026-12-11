import 'package:debug_deck/debug_deck.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';

import '../../config/env/index.dart';
import '../utils/index.dart';
import 'api_interceptor.dart';
import 'connectivity_interceptor.dart';
import 'connectivity_service.dart';
import 'failure_mapper.dart';
import 'token_storage.dart';

class ApiClient {
  ApiClient({
    Dio? dio,
    TokenStorage? tokens,
    ConnectivityService? connectivity,
    Future<void> Function()? onUnauthorized,
  }) : _dio = dio ?? _buildDio(tokens, connectivity, onUnauthorized);

  final Dio _dio;

  Dio get raw => _dio;

  static Dio _buildDio(
    TokenStorage? tokens,
    ConnectivityService? connectivity,
    Future<void> Function()? onUnauthorized,
  ) {
    final config = AppConfig.instance;
    final dio = Dio(
      BaseOptions(
        baseUrl: config.baseUrl,
        connectTimeout: config.connectTimeout,
        receiveTimeout: config.receiveTimeout,
        contentType: Headers.jsonContentType,
        responseType: ResponseType.json,
        // The backend tells the app from the dashboard by the missing browser
        // `Origin`; this header makes it explicit. Student-only rules (e.g.
        // workspace accounts being refused here) key off it.
        headers: const {'x-client-type': 'mobile'},
      ),
    );
    // Connectivity first: an offline request is rejected here and never reaches
    // auth/logging or the network.
    if (connectivity != null) {
      dio.interceptors.add(ConnectivityInterceptor(connectivity));
    }
    // Attaches the bearer token, captures `set-auth-token` on auth calls, and
    // reports a rejected token so the session can be torn down app-wide.
    if (tokens != null) {
      dio.interceptors.add(
        ApiInterceptor(tokens, onUnauthorized: onUnauthorized),
      );
    }

    if (kDebugMode && config.enableLogging) {
      dio.interceptors.add(
        PrettyDioLogger(
          requestHeader: true,
          requestBody: true,
          responseHeader: false,
          responseBody: true,
          error: true,
          compact: true,
          maxWidth: 120,
        ),
      );
    }

    // Capture requests/responses for the debug_deck network inspector. Added
    // last so it records the final, fully-decorated request. Inert in prod.
    if (kDebugMode && DebugTools.enabled) {
      dio.interceptors.add(DebugTools.dioInterceptor());
    }
    return dio;
  }

  Future<Result<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic json) parser,
    CancelToken? cancelToken,
  }) {
    return _request(
      () => _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
      ),
      parser,
    );
  }

  Future<Result<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic json) parser,
    CancelToken? cancelToken,
  }) {
    return _request(
      () => _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
      ),
      parser,
    );
  }

  Future<Result<T>> put<T>(
    String path, {
    Object? data,
    required T Function(dynamic json) parser,
    CancelToken? cancelToken,
  }) {
    return _request(
      () => _dio.put<dynamic>(path, data: data, cancelToken: cancelToken),
      parser,
    );
  }

  Future<Result<T>> patch<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic json) parser,
    CancelToken? cancelToken,
  }) {
    return _request(
      () => _dio.patch<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
      ),
      parser,
    );
  }

  Future<Result<T>> delete<T>(
    String path, {
    Object? data,
    required T Function(dynamic json) parser,
    CancelToken? cancelToken,
  }) {
    return _request(
      () => _dio.delete<dynamic>(path, data: data, cancelToken: cancelToken),
      parser,
    );
  }

  Future<Result<T>> _request<T>(
    Future<Response<dynamic>> Function() send,
    T Function(dynamic json) parser,
  ) async {
    try {
      final response = await send();
      return Result.success(parser(response.data));
    } catch (e) {
      // Covers Dio errors, parser/ParseException failures and anything else.
      return Result.failure(mapErrorToFailure(e));
    }
  }
}
