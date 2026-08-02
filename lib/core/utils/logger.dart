import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../../config/env/index.dart';

/// Thin logging wrapper so call-sites don't sprinkle `print` around and so
/// logging can be toggled via [AppConfig.enableLogging].
abstract final class AppLogger {
  const AppLogger._();

  // Never throw from logging: if the config isn't initialised yet (tests,
  // early startup), logging is simply off rather than crashing the caller.
  static bool get _enabled => AppConfig.maybeInstance?.enableLogging ?? false;

  /// `developer.log` alone is invisible for anything logged during startup:
  /// it only reaches the VM service, so it never appears in `adb logcat`, and
  /// records emitted before `flutter run` attaches are dropped entirely. Since
  /// the auth bootstrap runs inside `setupLocator()` — before `runApp` — that
  /// is precisely the window we most need to see. `debugPrint` goes straight to
  /// logcat/stdout, so mirror to both.
  static void _emit(Object? message, String name) {
    if (!_enabled) return;
    developer.log('$message', name: name);
    debugPrint('[$name] $message');
  }

  static void d(Object? message, {String name = 'DEBUG'}) =>
      _emit(message, name);

  static void i(Object? message, {String name = 'INFO'}) =>
      _emit(message, name);

  static void e(
    Object? message, {
    String name = 'ERROR',
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!_enabled) return;
    developer.log(
      '$message',
      name: name,
      error: error,
      stackTrace: stackTrace,
      level: 1000,
    );
    debugPrint('[$name] $message${error == null ? '' : ' | $error'}');
  }
}
