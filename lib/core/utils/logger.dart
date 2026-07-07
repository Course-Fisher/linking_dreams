import 'dart:developer' as developer;

import '../../config/env/index.dart';

/// Thin logging wrapper so call-sites don't sprinkle `print` around and so
/// logging can be toggled per flavor via [AppConfig.enableLogging].
abstract final class AppLogger {
  const AppLogger._();

  static bool get _enabled => AppConfig.instance.enableLogging;

  static void d(Object? message, {String name = 'DEBUG'}) {
    if (_enabled) developer.log('$message', name: name);
  }

  static void i(Object? message, {String name = 'INFO'}) {
    if (_enabled) developer.log('$message', name: name);
  }

  static void e(
    Object? message, {
    String name = 'ERROR',
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (_enabled) {
      developer.log(
        '$message',
        name: name,
        error: error,
        stackTrace: stackTrace,
        level: 1000,
      );
    }
  }
}
