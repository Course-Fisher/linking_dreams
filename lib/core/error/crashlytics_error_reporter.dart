import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../utils/index.dart';
import 'error_reporter.dart';

/// the service locator.
class CrashlyticsErrorReporter implements ErrorReporter {
  const CrashlyticsErrorReporter();

  @override
  Future<void> report(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    bool fatal = false,
    Map<String, Object?> context = const {},
  }) async {
    // Unconditional and first: a crash is never lost to a Crashlytics failure,
    // and debug builds keep the readable console output they always had.
    AppLogger.e(
      reason ?? 'Unhandled error${context.isEmpty ? '' : ' $context'}',
      name: fatal ? 'FATAL' : 'ERROR',
      error: error,
      stackTrace: stackTrace,
    );

    // Debug crashes are the ones already on screen in front of you. Uploading
    // them buries the real ones under noise from every hot reload.
    if (kDebugMode) return;

    // `Firebase.initializeApp` is allowed to fail — main() treats it as
    // non-fatal so the app still runs without push. Without an app,
    // `FirebaseCrashlytics.instance` throws, and a throw *inside* the error
    // handler would replace the original crash with a confusing second one.
    if (Firebase.apps.isEmpty) return;

    try {
      final crashlytics = FirebaseCrashlytics.instance;
      for (final entry in context.entries) {
        await crashlytics.setCustomKey(entry.key, '${entry.value}');
      }
      await crashlytics.recordError(
        error,
        stackTrace,
        reason: reason,
        // Fatal reports land in Crashlytics' crash-free-users metric; handled
        // ones stay in the non-fatal tab. `bootstrap` already draws that line.
        fatal: fatal,
      );
    } catch (e) {
      // Never let reporting throw: the caller is usually an error handler.
      AppLogger.e('Crashlytics upload failed: $e', name: 'ERROR');
    }
  }
}
