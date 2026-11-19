import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/index.dart';
import '../models/index.dart';
import 'notification_payload_log.dart';

/// The live in-app feed: `GET /notifications/stream`, a Server-Sent Events
/// stream scoped to the signed-in caller.
///
/// Two event names come down the wire:
///  * `notification` — `data` is one notification in the user shape; surfaced
///    on [onNotification] so the badge and list update instantly.
///  * `heartbeat` — every 25s with empty `data`, purely to hold the connection
///    open. Swallowed here.
///
/// The stream is in-process **per server instance**, so it is best-effort live
/// delivery and never a guarantee. That's what [onResubscribe] is for: it fires
/// after every reconnect so the caller can re-fetch `GET /notifications` and
/// pick up anything that happened while the socket was down.
abstract interface class NotificationStreamService {
  /// Notifications pushed while connected.
  Stream<NotificationModel> get onNotification;

  /// Fires once per successful *re*connect (never on the first connect, which
  /// the caller has already paired with a fresh load).
  Stream<void> get onResubscribe;

  bool get isConnected;

  /// Opens the stream and keeps it open, reconnecting with backoff. Safe to
  /// call repeatedly — a second call while connected is a no-op.
  void connect();

  /// Closes the stream and stops reconnecting.
  Future<void> disconnect();

  Future<void> dispose();
}

class NotificationStreamServiceImpl implements NotificationStreamService {
  NotificationStreamServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  final StreamController<NotificationModel> _notifications =
      StreamController<NotificationModel>.broadcast();
  final StreamController<void> _resubscribes =
      StreamController<void>.broadcast();

  /// Backoff schedule between reconnect attempts, capped at the last entry.
  static const List<Duration> _backoff = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 30),
  ];

  CancelToken? _cancelToken;
  StreamSubscription<String>? _lines;
  Timer? _retryTimer;
  int _attempt = 0;

  /// True between `connect()` and `disconnect()` — i.e. "we *want* a stream",
  /// as opposed to [isConnected] which is "we currently *have* one".
  bool _wanted = false;
  bool _connected = false;

  /// Set once the first connection has succeeded, so [onResubscribe] only fires
  /// for genuine reconnects.
  bool _hadFirstConnection = false;

  @override
  Stream<NotificationModel> get onNotification => _notifications.stream;

  @override
  Stream<void> get onResubscribe => _resubscribes.stream;

  @override
  bool get isConnected => _connected;

  @override
  void connect() {
    if (_wanted && (_connected || _cancelToken != null)) return;
    _wanted = true;
    _attempt = 0;
    unawaited(_open());
  }

  @override
  Future<void> disconnect() async {
    _wanted = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _teardown();
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _notifications.close();
    await _resubscribes.close();
  }

  Future<void> _teardown() async {
    _connected = false;
    _cancelToken?.cancel('stream closed');
    _cancelToken = null;
    await _lines?.cancel();
    _lines = null;
  }

  Future<void> _open() async {
    if (!_wanted) return;
    final cancelToken = CancelToken();
    _cancelToken = cancelToken;

    try {
      final response = await _apiClient.raw.get<ResponseBody>(
        ApiEndpoints.notificationStream,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {
            'Accept': 'text/event-stream',
            // Proxies that buffer would defeat the point of an event stream.
            'Cache-Control': 'no-cache',
          },
          // An SSE connection is idle by design between events. The app-wide
          // receive timeout would kill it between heartbeats, so disable it —
          // Dio only enforces a receive timeout greater than zero.
          receiveTimeout: Duration.zero,
        ),
      );

      final body = response.data;
      if (body == null) throw StateError('empty SSE body');

      _connected = true;
      _attempt = 0;
      if (_hadFirstConnection) {
        if (!_resubscribes.isClosed) _resubscribes.add(null);
      } else {
        _hadFirstConnection = true;
      }
      AppLogger.i('SSE connected', name: 'NOTIFY');

      String? eventName;
      final dataLines = <String>[];

      _lines = body.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              // A blank line terminates a frame; dispatch what we collected.
              if (line.isEmpty) {
                _dispatch(eventName, dataLines.join('\n'));
                eventName = null;
                dataLines.clear();
                return;
              }
              // Lines starting with ':' are comments (some servers use them as
              // keep-alives) — ignore them.
              if (line.startsWith(':')) return;

              final separator = line.indexOf(':');
              if (separator == -1) return;
              final field = line.substring(0, separator);
              // A single optional space after the colon is part of the SSE
              // framing, not the value.
              var value = line.substring(separator + 1);
              if (value.startsWith(' ')) value = value.substring(1);

              if (field == 'event') {
                eventName = value;
              } else if (field == 'data') {
                dataLines.add(value);
              }
            },
            onDone: () => _scheduleReconnect('stream ended'),
            onError: (Object error, StackTrace _) =>
                _scheduleReconnect('stream error: $error'),
            cancelOnError: true,
          );
    } catch (e) {
      // A cancel is us calling `disconnect()`, not a dropped connection.
      if (e is DioException && CancelToken.isCancel(e)) return;
      _scheduleReconnect('connect failed: $e');
    }
  }

  void _dispatch(String? event, String data) {
    // `heartbeat` (empty data, every 25s) exists only to hold the socket open.
    if (event != 'notification' || data.isEmpty) return;
    try {
      final json = jsonDecode(data);
      if (json is! Map<String, dynamic>) return;
      // Dio never logs a body for this request — the response is a raw byte
      // stream — so this is the only place an SSE payload is visible.
      NotificationPayloadLog.row(json, source: 'SSE event: notification');
      final notification = NotificationModel.fromJson(json);
      if (!_notifications.isClosed) _notifications.add(notification);
    } catch (e) {
      AppLogger.e('Dropping malformed SSE frame: $e', name: 'NOTIFY');
    }
  }

  void _scheduleReconnect(String reason) {
    if (!_wanted) return;
    _connected = false;
    unawaited(_teardown());

    final delay = _backoff[_attempt.clamp(0, _backoff.length - 1)];
    _attempt++;
    AppLogger.i(
      'SSE dropped ($reason) — retrying in ${delay.inSeconds}s',
      name: 'NOTIFY',
    );
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      // `_teardown` nulled the token; only reconnect if still wanted.
      if (_wanted) unawaited(_open());
    });
  }
}
