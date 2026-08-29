import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/index.dart';
import '../models/index.dart';

/// Captures exactly what the backend sent for a notification, at the boundary
/// of each transport, **before** any parsing decision is made.
///
/// Why this exists rather than leaning on the Dio logger: `PrettyDioLogger`
/// only sees REST calls, and it truncates. The SSE feed is a raw byte stream —
/// Dio never logs a response body for it — and FCM pushes never touch Dio at
/// all. Those are precisely the two channels you need to see when a tap goes
/// nowhere, so each one reports itself here.
///
/// Pairs with the `No route for …` line from `NotificationDeepLink`: this shows
/// what arrived, that shows what was done with it.
///
/// Every entry point bails on `!kDebugMode` before touching the payload. That
/// is stronger than relying on [AppLogger] being silent: the encoding and
/// target-parsing here happen in the *arguments*, so a silent logger would
/// still have paid for a full `jsonEncode` of every push and every page of
/// notifications before discarding the result. Bailing first also lets AOT drop
/// this class entirely — no payload strings reach a release binary.
abstract final class NotificationPayloadLog {
  const NotificationPayloadLog._();

  static const String _tag = 'NOTIFY-RAW';

  /// One page of `GET /notifications`: a compact line per row, plus the full
  /// JSON of any row the app won't be able to route (the interesting ones).
  static void page(Object? json) {
    if (!kDebugMode) return;
    final map = json is Map<String, dynamic> ? json : null;
    final data = (map?['data'] ?? json);
    if (data is! List) {
      AppLogger.d('GET /notifications → ${_encode(json)}', name: _tag);
      return;
    }

    AppLogger.d(
      'GET /notifications → ${data.length} row(s), '
      'page=${map?['page']} limit=${map?['limit']} hasMore=${map?['hasMore']}'
      '${map != null && map.containsKey('meta') ? ' meta=${_encode(map['meta'])}' : ''}',
      name: _tag,
    );
    for (final row in data) {
      if (row is! Map<String, dynamic>) continue;
      AppLogger.d('  ${_summarise(row)}', name: _tag);
      // A row with nowhere to go is the one you'll want the raw JSON for.
      if (!_isRoutable(row)) {
        AppLogger.d('    raw: ${_encode(row)}', name: _tag);
      }
    }
  }

  /// A single notification — `GET /notifications/:id`, or an SSE arrival.
  /// Always dumps the whole payload; there's only one of them.
  static void row(Object? json, {required String source}) {
    if (!kDebugMode) return;
    AppLogger.d('$source → ${_encode(json)}', name: _tag);
    if (json is Map<String, dynamic>) {
      AppLogger.d('  ${_summarise(json)}', name: _tag);
    }
  }

  /// An FCM push. [phase] is how it reached us: `foreground`, `opened`
  /// (tapped from the background) or `launch` (tapped from terminated).
  ///
  /// Remember every value in an FCM `data` block is a **string** — an integer
  /// here would be the anomaly, not the norm.
  static void push(Map<String, dynamic> data, {required String phase}) {
    if (!kDebugMode) return;
    AppLogger.d('push[$phase] data → ${_encode(data)}', name: _tag);
    final target = NotificationTarget.fromPushData(data);
    AppLogger.d(
      '  notificationId=${data['notificationId']} type=${data['type']} '
      'targetType=${data['targetType']} targetId=${data['targetId']} '
      'courseId=${data['courseId']} deepLink=${data['deepLink']} '
      '→ parsed ${target ?? 'NO TARGET'}',
      name: _tag,
    );
  }

  /// The routing-relevant fields of a notification row, on one line.
  ///
  /// `targetType`/`targetCourseId` are the **raw columns** — null for
  /// everything except `class_cancelled` — and are shown only so a mismatch
  /// against the computed `target` is visible. Never route on them.
  static String _summarise(Map<String, dynamic> row) {
    final target = NotificationTarget.fromJson(row['target']);
    final deepLink = row['deepLink'];
    final parsed = target ?? NotificationTarget.tryParseDeepLink('$deepLink');

    final buffer = StringBuffer()
      ..write('#${row['id']} ${row['type']}')
      ..write(' relatedId=${row['relatedId']}')
      ..write(
        ' target=${row['target'] == null ? 'null' : _encode(row['target'])}',
      )
      ..write(' deepLink=${deepLink ?? 'null'}');

    // Only worth the noise when the raw columns are actually populated.
    if (row['targetType'] != null || row['targetCourseId'] != null) {
      buffer.write(
        ' [raw columns: targetType=${row['targetType']} '
        'targetCourseId=${row['targetCourseId']}]',
      );
    }

    if (parsed == null) {
      buffer.write('  ⚠️ no destination — tap opens the list');
    } else if (parsed.courseId == null && parsed.type.needsCourseContext) {
      // The exact shape that made announcement taps do nothing.
      buffer.write(
        '  ⚠️ ${parsed.rawType} without courseId — unreachable, the '
        '${parsed.rawType} screens only exist inside a course',
      );
    }
    return buffer.toString();
  }

  static bool _isRoutable(Map<String, dynamic> row) {
    final target =
        NotificationTarget.fromJson(row['target']) ??
        NotificationTarget.tryParseDeepLink('${row['deepLink']}');
    if (target == null) return false;
    return !(target.type.needsCourseContext && target.courseId == null);
  }

  static String _encode(Object? value) {
    try {
      return jsonEncode(value);
    } catch (_) {
      // A payload that won't round-trip through JSON is itself worth seeing.
      return '$value';
    }
  }
}
