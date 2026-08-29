// `AppConstants.appVersion` is hand-written but shown to users (the profile
// screen's "v1.0.0+1" and the About dialog) and reported to debug_deck. Nothing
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
}
