import 'package:flutter/foundation.dart';

import '../utils/index.dart';

/// Sink for *handled and unhandled* errors. This is the one place to plug in a
/// crash-reporting service (Crashlytics, Sentry, …) — swap the registered
/// implementation in the service locator and the whole app reports through it.
abstract interface class ErrorReporter {
  Future<void> report(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    bool fatal,
    Map<String, Object?> context,
  });
}

/// Default reporter: logs to the console in debug via [AppLogger]. In release,
/// forward to your crash service where the TODO is marked.
class ConsoleErrorReporter implements ErrorReporter {
  const ConsoleErrorReporter();

  @override
  Future<void> report(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    bool fatal = false,
    Map<String, Object?> context = const {},
  }) async {
    AppLogger.e(
      reason ?? 'Unhandled error${context.isEmpty ? '' : ' $context'}',
      name: fatal ? 'FATAL' : 'ERROR',
      error: error,
      stackTrace: stackTrace,
    );

    if (!kDebugMode) {
      // TODO: forward to Crashlytics / Sentry, e.g.
      // await FirebaseCrashlytics.instance.recordError(error, stackTrace,
      //     reason: reason, fatal: fatal);
    }
  }
}
