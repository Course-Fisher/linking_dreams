import 'package:intl/intl.dart';

extension DateTimeExtensions on DateTime {
  /// 10 Oct 2024
  String formatToDMY() => DateFormat('d MMM yyyy').format(this);

  /// 2055/09/23
  String get yyyymmdd => DateFormat('yyyy/MM/dd').format(this);

  /// 2055-09-23
  String get yyyymmddDash => DateFormat('yyyy-MM-dd').format(this);

  /// Sep 07
  String get mmmdd {
    final month = DateFormat('MMM').format(this);
    final day = this.day.toString().padLeft(2, '0');
    return '$month $day';
  }

  /// Oct 6, 2021
  String get mmmddyyyy => DateFormat.yMMMd().format(this);

  /// 2021
  String get yyyy => DateFormat('yyyy').format(this);

  /// August, 2022
  String get mmmmyyyy => DateFormat('MMMM, yyyy').format(this);

  /// Apr 03, 2022, 12:00 AM
  String get mmmddyyyyhhmma => DateFormat('MMM dd, yyyy, hh:mm a').format(this);

  /// April
  String get mmmm => DateFormat('MMMM').format(this);

  /// 09:41 AM
  String get hhmma => DateFormat('hh:mm a').format(this);

  /// Whether both fall on the same calendar day — compared in whatever zone
  /// they carry, so convert to local first if that's the day you mean.
  bool isSameDayAs(DateTime other) =>
      year == other.year && month == other.month && day == other.day;

  /// Whether this is today, locally.
  bool get isToday => toLocal().isSameDayAs(DateTime.now());

  /// Elapsed time since this date, e.g. "3hrs 4min".
  String formatTimeDifference() {
    final Duration difference = DateTime.now().difference(this);
    final int hours = difference.inHours;
    final int minutes = difference.inMinutes % 60;

    final String hoursString = hours > 0 ? '${hours}hrs' : '';
    final String minutesString = minutes > 0 ? '${minutes}min' : '';

    if (hoursString.isNotEmpty && minutesString.isNotEmpty) {
      return '$hoursString $minutesString';
    } else if (hoursString.isNotEmpty) {
      return hoursString;
    } else {
      return minutesString;
    }
  }
}
