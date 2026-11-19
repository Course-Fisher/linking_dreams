import 'package:dio/dio.dart';

import '../error/index.dart';

/// The single boundary that converts *any* thrown error into a domain
/// [Failure]. Repositories can wrap their logic in `try/catch (e) { return
/// Result.failure(mapErrorToFailure(e)); }` and be sure the UI gets something
/// meaningful — no matter the source (Dio, parsing, cache, or unknown).
Failure mapErrorToFailure(Object error) {
  return switch (error) {
    Failure f => f,
    DioException e => _fromDio(e),
    ParseException e => Failure.unknown(e.message),
    CacheException e => Failure.cache(e.message),
    PreconditionException e => Failure.unknown(e.message),
    _ => Failure.unknown(error.toString()),
  };
}

Failure _fromDio(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const Failure.timeout();

    case DioExceptionType.cancel:
      return const Failure.cancelled();

    case DioExceptionType.connectionError:
      return const Failure.network();

    case DioExceptionType.badCertificate:
      return const Failure.network('Invalid server certificate.');

    case DioExceptionType.badResponse:
      return _fromResponse(e.response);

    case DioExceptionType.unknown:
      return Failure.unknown(e.message);
  }
}

Failure _fromResponse(Response<dynamic>? response) {
  final statusCode = response?.statusCode ?? 0;
  final data = response?.data;
  final message = _extractMessage(data) ?? 'Request failed ($statusCode).';

  final code = data is Map<String, dynamic> ? data['code']?.toString() : null;

  switch (statusCode) {
    case 401:
      return Failure.unauthorized(message);
    case 403:
      // Preserve coded 403s (e.g. EMAIL_NOT_VERIFIED) so callers can branch on
      // them; plain permission 403s stay a generic unauthorized failure.
      return code != null
          ? Failure.server(statusCode: 403, message: message, code: code)
          : Failure.unauthorized(message);
    case 404:
      return Failure.notFound(message);
    case 422:
      return Failure.validation(
        errors: _extractFieldErrors(data),
        message: message,
      );
    default:
      return Failure.server(
        statusCode: statusCode,
        message: message,
        code: code,
      );
  }
}

String? _extractMessage(dynamic data) {
  if (data is Map<String, dynamic>) {
    final message = data['message'] ?? data['error'] ?? data['detail'];
    if (message is String && message.isNotEmpty) return message;
  }
  return null;
}

/// Normalises common server shapes for field errors:
/// `{ "errors": { "email": ["is invalid"] } }` or
/// `{ "errors": { "email": "is invalid" } }`.
Map<String, List<String>> _extractFieldErrors(dynamic data) {
  final result = <String, List<String>>{};
  if (data is Map<String, dynamic> && data['errors'] is Map) {
    (data['errors'] as Map).forEach((key, value) {
      result['$key'] = switch (value) {
        List list => list.map((e) => '$e').toList(),
        _ => ['$value'],
      };
    });
  }
  return result;
}
