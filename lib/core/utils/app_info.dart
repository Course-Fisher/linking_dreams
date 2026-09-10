import 'package:package_info_plus/package_info_plus.dart';

import '../constants/index.dart';

class AppInfo {
  const AppInfo({required this.version, required this.buildNumber});

  final String version;
  final String buildNumber;

  String get versionWithBuild =>
      buildNumber.isEmpty ? version : '$version ($buildNumber)';

  String get pubspecVersion =>
      buildNumber.isEmpty ? version : '$version+$buildNumber';

  static Future<AppInfo> load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) {
        return AppInfo(version: info.version, buildNumber: info.buildNumber);
      }
    } catch (_) {
      // MissingPluginException in tests, or a platform quirk — use the fallback.
    }
    return AppInfo.fallback;
  }

  static AppInfo get fallback {
    final parts = AppConstants.appVersion.split('+');
    return AppInfo(
      version: parts.first,
      buildNumber: parts.length > 1 ? parts[1] : '',
    );
  }
}
