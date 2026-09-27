import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/index.dart';
import '../../../firebase_options.dart';
import '../models/index.dart';
import 'notification_payload_log.dart';

/// A push message, stripped of Firebase types so cubits and widgets never
/// import `firebase_messaging`.
///
/// The server sends an FCM `notification` block with a fixed [title]
/// ("Course Fisher") and the notification's `message` as [body]; anything the
/// backend attaches for routing arrives in [data]:
///
/// ```json
/// { "notificationId": "1042", "type": "class_reminder",
///   "targetType": "module", "targetId": "88", "courseId": "12",
///   "deepLink": "linkingdreams://module/88?courseId=12" }
/// ```
///
/// Every value is a **string** — FCM allows nothing else in a data block — so
/// the ids are parsed rather than cast. `targetType`/`targetId`/`deepLink` are
/// omitted entirely when the notification has no natural destination.
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;
  final Map<String, dynamic> data;

  /// The notification id carried in the payload, when there is one — lets a tap
  /// open the exact notification instead of just the list.
  int? get notificationId {
    final raw = data['notificationId'] ?? data['id'];
    if (raw is num) return raw.toInt();
    return int.tryParse('$raw');
  }

  /// The raw `linkingdreams://…` URL, for logging. Route with [target].
  String? get deepLink {
    final value = data['deepLink']?.toString().trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// Where tapping this push should land, straight from the payload — null when
  /// the push carries no destination, in which case the tap opens the list.
  NotificationTarget? get target => NotificationTarget.fromPushData(data);
}

/// Wraps FCM: permission, the registration token, and the three ways a message
/// reaches the app (foreground, tap-from-background, tap-from-terminated).
///
/// Push is only ever a *nudge* — the server persists every notification
/// regardless, so the list endpoint stays the source of truth. Nothing here
/// tries to build an in-memory feed out of push payloads.
abstract interface class PushService {
  /// Boots Firebase and asks for notification permission. Returns the FCM
  /// registration token, or null when push is unavailable or denied.
  Future<String?> initialize();

  /// Fires whenever FCM rotates the token — the new value must be re-registered
  /// with the server, and it can happen at any time, not just at login.
  Stream<String> get onTokenRefresh;

  /// Messages that arrive while the app is foregrounded. iOS shows nothing for
  /// these by default, and on Android the tray notification is suppressed —
  /// the in-app SSE feed is what the user sees instead.
  Stream<PushMessage> get onForegroundMessage;

  /// A notification the user *tapped* to open the app (from background).
  Stream<PushMessage> get onMessageOpened;

  /// The notification that launched the app from a terminated state, if any.
  /// Returns null (and only ever fires once) otherwise.
  Future<PushMessage?> initialMessage();

  /// Drops this device's token at the FCM end. Called on sign-out alongside
  /// `DELETE /notifications/device-tokens/:token`, so a shared device stops
  /// receiving the previous account's push even if the API call fails.
  Future<void> deleteToken();
}

/// Handles a push that arrives while the app is terminated or backgrounded.
///
/// Must be a top-level function: the Flutter engine spins up a *separate*
/// isolate for it, with none of the app's state. There's nothing to do here —
/// the server already persisted the notification and FCM renders the tray entry
/// itself — but registering the handler is what lets Android deliver the
/// message at all.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Nothing to *do* — the server already persisted the notification and FCM
  // renders the tray entry itself; the app reconciles against
  // `GET /notifications` when it next opens.
  //
  // It's still worth printing the payload: this isolate is the only place a
  // push that arrives while the app is backgrounded can be observed at all.
  // `AppLogger` is unusable here (the isolate never ran DI, so `AppConfig` is
  // uninitialised and it would silently no-op), hence `debugPrint` guarded on
  // the build mode.
  if (kDebugMode) {
    debugPrint('[NOTIFY-RAW] push[background] data → ${message.data}');
  }
}

class FirebasePushService implements PushService {
  FirebasePushService();

  final StreamController<PushMessage> _foreground =
      StreamController<PushMessage>.broadcast();
  final StreamController<PushMessage> _opened =
      StreamController<PushMessage>.broadcast();

  FirebaseMessaging? _messaging;
  bool _initialized = false;

  @override
  Stream<String> get onTokenRefresh =>
      _messaging?.onTokenRefresh ?? const Stream<String>.empty();

  @override
  Stream<PushMessage> get onForegroundMessage => _foreground.stream;

  @override
  Stream<PushMessage> get onMessageOpened => _opened.stream;

  @override
  Future<String?> initialize() async {
    try {
      if (!_initialized) {
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform,
          );
        }
        // `onBackgroundMessage` is deliberately NOT registered here — it is
        // registered in `main.dart` before `runApp`, which is the only place
        // the background isolate can find it. See the comment there.
        final messaging = FirebaseMessaging.instance;
        _messaging = messaging;

        // iOS suppresses a push banner while the app is foregrounded unless it
        // is told otherwise — the plugin's default presentation options are
        // `none`, so `onMessage` fires and the UI updates but the user sees
        // nothing. Android ignores this call entirely; there the FCM SDK never
        // posts a tray notification for a foreground message and showing one
        // would need a local-notifications plugin (see CLAUDE.md §7d).
        unawaited(
          messaging.setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          ),
        );

        FirebaseMessaging.onMessage.listen((message) {
          NotificationPayloadLog.push(message.data, phase: 'foreground');
          if (!_foreground.isClosed) _foreground.add(_toPushMessage(message));
        });
        FirebaseMessaging.onMessageOpenedApp.listen((message) {
          NotificationPayloadLog.push(message.data, phase: 'opened');
          if (!_opened.isClosed) _opened.add(_toPushMessage(message));
        });
        _initialized = true;
      }

      final messaging = _messaging!;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        AppLogger.i('Push permission denied — no token', name: 'NOTIFY');
        return null;
      }

      // On iOS the FCM token is only minted once APNs has handed over its own,
      // which can lag a fraction behind `requestPermission`. `getToken` waits
      // for it, but returns null if APNs never answers (e.g. simulator).
      final token = await messaging.getToken();
      AppLogger.i(
        'FCM token ${token == null ? 'unavailable' : 'acquired'}',
        name: 'NOTIFY',
      );
      // The value itself, debug builds only: sending a test push from the
      // Firebase console needs the literal token, and there is no other way to
      // read it off a device. Never logged in release — a registration token
      // is enough to deliver a notification to this specific device.
      if (kDebugMode && token != null) {
        debugPrint('[NOTIFY-RAW] FCM token → $token');
      }
      return token;
    } catch (e) {
      // A missing/misconfigured Firebase setup must not take the app down —
      // notifications degrade to the SSE feed and the list.
      AppLogger.e('Push init failed: $e', name: 'NOTIFY');
      return null;
    }
  }

  @override
  Future<PushMessage?> initialMessage() async {
    try {
      final message = await _messaging?.getInitialMessage();
      if (message == null) return null;
      NotificationPayloadLog.push(message.data, phase: 'launch');
      return _toPushMessage(message);
    } catch (e) {
      AppLogger.e('Reading initial push message failed: $e', name: 'NOTIFY');
      return null;
    }
  }

  @override
  Future<void> deleteToken() async {
    try {
      await _messaging?.deleteToken();
    } catch (e) {
      AppLogger.e('Deleting FCM token failed: $e', name: 'NOTIFY');
    }
  }

  static PushMessage _toPushMessage(RemoteMessage message) {
    return PushMessage(
      title: message.notification?.title,
      body: message.notification?.body,
      data: message.data,
    );
  }
}

/// A no-op [PushService] for platforms/builds without Firebase (and for tests).
/// Everything else keeps working — the SSE feed and the list are unaffected.
@visibleForTesting
class NoopPushService implements PushService {
  const NoopPushService();

  @override
  Future<String?> initialize() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();

  @override
  Stream<PushMessage> get onForegroundMessage =>
      const Stream<PushMessage>.empty();

  @override
  Stream<PushMessage> get onMessageOpened => const Stream<PushMessage>.empty();

  @override
  Future<PushMessage?> initialMessage() async => null;

  @override
  Future<void> deleteToken() async {}
}
