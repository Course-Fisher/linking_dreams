/// Class schedules are Nepal times. The course page prints its hours as plain
/// Nepal clock times (`"19:45:00"`), and a class's `liveStartedAt` is an
/// instant in UTC — so to agree with the course page wherever the phone is,
/// class times are shown on the Kathmandu clock, not the phone's.
///
/// Asia/Kathmandu is a fixed UTC+05:45 with no daylight saving (since 1986),
/// so no timezone database is needed.
abstract final class NepalTime {
  const NepalTime._();

  static const Duration offset = Duration(hours: 5, minutes: 45);

  /// The Kathmandu wall-clock reading of [instant]. The result's fields
  /// (year … minute) read Nepal time; it's flagged UTC only so that
  /// formatting never shifts it again. Use it for display and for "which
  /// day", never to compare against another instant.
  static DateTime of(DateTime instant) => instant.toUtc().add(offset);

  /// Kathmandu's wall clock right now.
  static DateTime now() => of(DateTime.now());

  /// The Kathmandu calendar date of [instant], at 00:00.
  static DateTime dateOf(DateTime instant) {
    final n = of(instant);
    return DateTime.utc(n.year, n.month, n.day);
  }

  /// Whether [instant] falls on today's date in Kathmandu.
  static bool isToday(DateTime instant) => dateOf(instant) == dateOf(DateTime.now());
}

extension NepalTimeX on DateTime {
  /// This instant on the Kathmandu clock — see [NepalTime.of].
  DateTime get inNepal => NepalTime.of(this);

  /// Whether this instant falls on today's date in Kathmandu.
  bool get isTodayInNepal => NepalTime.isToday(this);
}
