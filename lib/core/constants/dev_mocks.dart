import 'package:flutter/foundation.dart';

/// Stand-ins for data the backend hasn't started sending yet, so a flow can be
/// driven end-to-end while the other half is still being built.
///
/// Every switch here defaults to [kDebugMode] and must stay that way — a
/// fabricated link reaching a student is worse than a disabled button. Tests
/// turn them off in `setUpAll` so they keep asserting against real API shapes.
abstract final class DevMocks {
  /// Stands [joinClassUrl] in for a class the API gave no live link, so the
  /// "Join class" path can be tapped through locally. Flip to `false` to see
  /// exactly what the backend sends.
  static bool fakeJoinClassUrl = kDebugMode;

  /// The stand-in link. Deliberately the obvious placeholder Meet id, so it
  /// can't be mistaken for a real class in a screenshot or a bug report.
  static const String joinClassUrl = 'https://meet.google.com/abc-defg-hij';

  /// Gives a class with no `startTime`/`endTime` the [classStart]–[classEnd]
  /// window, so the hero's time panel and its countdown can be seen before the
  /// backend starts sending a schedule.
  static bool fakeClassSchedule = kDebugMode;

  /// Today at 7 pm — or the top of the next hour once 7 has gone by, since a
  /// demo schedule is only worth looking at while it's still ahead.
  static DateTime get classStart {
    final now = DateTime.now();
    final seven = DateTime(now.year, now.month, now.day, 19);
    return seven.isAfter(now)
        ? seven
        : DateTime(now.year, now.month, now.day, now.hour + 1);
  }

  static DateTime get classEnd => classStart.add(const Duration(hours: 1));
}
