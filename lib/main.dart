import 'package:debug_deck/debug_deck.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config/index.dart';
import 'core/index.dart';
import 'firebase_options.dart';

void main() {
  bootstrap(() async {
    AppConfig.init();

    // Firebase backs push notifications (FCM). Initialised here rather than
    // lazily inside PushService so the background message isolate — which never
    // runs our DI — finds an app already configured. A failure is non-fatal:
    // notifications fall back to the in-app SSE feed and the list.
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (e) {
      AppLogger.e('Firebase init failed, push disabled: $e', name: 'NOTIFY');
    }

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
