import 'package:debug_deck/debug_deck.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config/index.dart';
import 'core/index.dart';
import 'feature/notification/index.dart';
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
      // Registered here, before `runApp`, because FlutterFire spawns a
      // *separate isolate* for a push that arrives while the app is
      // backgrounded or killed, and that isolate re-runs `main` — it finds the
      // entry point only if registration happened on the path to `runApp`.
      // Registering it lazily from `PushService.initialize()` (which only runs
      // once a signed-in user reaches the tab shell) means a fresh install that
      // has never signed in has no background entry point at all.
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    } catch (e) {
      AppLogger.e('Firebase init failed, push disabled: $e', name: 'NOTIFY');
    }

    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    // Read once, up front: the debug deck wants it for its banner and the
    // locator hands it to every screen that shows a version.
    final appInfo = await AppInfo.load();

    if (kDebugMode) {
      DebugTools.init(
        enabled:
            !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS),
        appInfo: DebugAppInfo(
          version: appInfo.pubspecVersion,
          environmentName: 'debug',
          baseUrl: AppConfig.instance.baseUrl,
          isNativeCall: false,
        ),
      );
    }

    await setupLocator(appInfo: appInfo);

    return const App();
  });
}
