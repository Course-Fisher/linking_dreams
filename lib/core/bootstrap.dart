import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'error/index.dart';
import 'observer/index.dart';

/// Boots the app inside a guarded zone so *every* error is captured in one
/// place:
///  - `FlutterError.onError` — errors in the widget/build/render pipeline.
///  - `PlatformDispatcher.onError` — errors outside the Flutter callbacks.
///  - `runZonedGuarded` — async errors that escape the above.
///  - `Bloc.observer` — errors thrown inside cubits/blocs.
///
/// Pass a [builder] that performs async setup (config, DI) and returns the root
/// widget:
/// ```dart
/// void main() => bootstrap(() async {
///   AppConfig.init(AppFlavor.dev);
///   await setupLocator();
///   return const App();
/// });
/// ```
Future<void> bootstrap(
  Future<Widget> Function() builder, {
  ErrorReporter reporter = const ConsoleErrorReporter(),
}) async {
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        reporter.report(
          details.exception,
          details.stack ?? StackTrace.current,
          reason: details.context?.toString() ?? 'FlutterError',
          fatal: false,
        );
      };

      WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
        reporter.report(error, stack, reason: 'PlatformDispatcher', fatal: true);
        return true;
      };

      Bloc.observer = AppBlocObserver(reporter);

      runApp(await builder());
    },
    (error, stack) =>
        reporter.report(error, stack, reason: 'Zone', fatal: true),
  );
}
