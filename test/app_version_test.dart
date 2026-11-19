// The version users see comes from the platform package (`AppInfo`), but
// `AppConstants.appVersion` is still the hand-written fallback that `AppInfo`
// parses when no platform channel answers — every widget test, for one. Nothing
// links it to the version Flutter actually builds with, so it silently goes
// stale the first time pubspec is bumped and no one thinks to bump it here.
// This test is that link.
import 'dart:io';

import 'package:course_fisher/core/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppConstants.appVersion matches the pubspec version', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final line = pubspec.firstWhere(
      (l) => l.startsWith('version:'),
      orElse: () => fail('pubspec.yaml has no top-level `version:` line'),
    );
    final version = line.split(':')[1].trim();

    expect(
      AppConstants.appVersion,
      version,
      reason:
          'pubspec.yaml says "$version" but AppConstants.appVersion says '
          '"${AppConstants.appVersion}". Bump both, or the app will show the '
          'wrong version to users and in crash reports.',
    );
  });

  test('AppInfo.fallback parses the constant into version and build', () {
    final info = AppInfo.fallback;
    expect('${info.version}+${info.buildNumber}', AppConstants.appVersion);
    expect(info.pubspecVersion, AppConstants.appVersion);
    expect(info.versionWithBuild, '${info.version} (${info.buildNumber})');
  });
}
