import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config/index.dart';
import 'core/index.dart';

void main() {
  // Runs the app inside a guarded zone: Flutter, platform, async and bloc
  // errors are all funnelled to the ErrorReporter. See core/bootstrap.dart.
  bootstrap(() async {
    AppConfig.init();

    // Draw behind the system bars so screens (e.g. the login hero) can paint
    // full-bleed up under the status bar. Paired with a transparent status-bar
    // colour set per-screen via AnnotatedRegion.
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    // On-device debug tools (network capture, perf, app info). Enabled in debug
    // builds only; completely inert when disabled.
    DebugTools.init(
      enabled: kDebugMode,
      appInfo: DebugAppInfo(
        version: AppConstants.appVersion,
        environmentName: kDebugMode ? 'debug' : 'release',
        baseUrl: AppConfig.instance.baseUrl,
        isNativeCall: false,
      ),
    );

    await setupLocator();

    return const App();
  });
}
