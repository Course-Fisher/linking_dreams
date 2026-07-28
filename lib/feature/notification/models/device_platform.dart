import 'package:flutter/foundation.dart';

/// The `platform` value sent with an FCM registration token in
/// `POST /notifications/device-tokens`.
enum DevicePlatform {
  ios('ios'),
  android('android'),
  web('web');

  const DevicePlatform(this.wire);

  final String wire;

  /// The platform this build is running on. Anything that isn't iOS or Android
  /// registers as `web` — the only other value the API accepts.
  static DevicePlatform get current {
    if (kIsWeb) return DevicePlatform.web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => DevicePlatform.ios,
      TargetPlatform.android => DevicePlatform.android,
      _ => DevicePlatform.web,
    };
  }
}
