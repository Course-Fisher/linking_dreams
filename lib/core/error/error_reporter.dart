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

/// Console-only reporter. Kept for tests and for anywhere Firebase is
/// deliberately absent; the app itself uses [CrashlyticsErrorReporter], which
/// logs the same way *and* uploads.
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
  }
}
