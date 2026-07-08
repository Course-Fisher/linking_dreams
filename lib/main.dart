import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config/index.dart';
import 'core/index.dart';

void main() {
  bootstrap(() async {
    AppConfig.init();

    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    DebugTools.init(
      enabled:
          kDebugMode &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS),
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
