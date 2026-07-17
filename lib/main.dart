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

// TODO: remove after testing
// 9806800001
// 9806800002
// 9806800003
// 9806800004
// 9806800005
// Password: Nepal@123

// OTP: 123456
