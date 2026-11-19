import 'package:dio/dio.dart';

import 'connectivity_service.dart';

/// The single, app-wide guard for "no internet connection". Sits in front of
/// every request so offline is handled in one place rather than per call.
///
/// When the device is offline it rejects the request immediately with a
/// `connectionError`, which `failure_mapper` turns into `Failure.network()` —
/// so the UI shows the standard "No connection" state without waiting for a
/// connect timeout.
///
/// On a slow/uncertain connection the check fails open (see
/// [ConnectivityService.isConnected]): the request proceeds and Dio's own
/// timeouts decide, surfacing `Failure.timeout()` rather than a misleading
/// "offline".
class ConnectivityInterceptor extends Interceptor {
  ConnectivityInterceptor(this._connectivity);

  final ConnectivityService _connectivity;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      if (await _connectivity.isConnected) {
        handler.next(options);
        return;
      }
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'No internet connection.',
        ),
      );
    } catch (e) {
      // [ConnectivityService.isConnected] is documented as never-throwing, but
      // guard anyway: a throw here must surface as a Failure, not a hang.
      handler.reject(
        DioException(
          requestOptions: options,
          error: e,
          type: DioExceptionType.unknown,
        ),
      );
    }
  }
}
