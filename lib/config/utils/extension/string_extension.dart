import 'package:intl/intl.dart';

/// String helpers for formatting numbers and parsing/formatting dates.
extension StringExtension on String {
  String toTitleCase() {
    return split(' ')
        .map(
          (word) => word.isNotEmpty
              ? word[0].toUpperCase() + word.substring(1).toLowerCase()
              : '',
        )
        .join(' ');
  }

  /// Adds thousands separators (Indian grouping). Returns original on failure.
  String formatWithCommas() {
    try {
      if (isEmpty) return this;
      final double value = double.parse(trim());
      final NumberFormat comaFormat = NumberFormat('#,##,###.##');
      return comaFormat.format(value);
    } catch (e) {
      return this;
    }
  }

  /// Formats a numeric string with commas and exactly 2 decimals (absolute).
  /// e.g. '1234.5' -> '1,234.50', 'invalid' -> 'invalid'.
  String formatWithCommasAndDecimals() {
    try {
      if (isEmpty || trim() == '0.00' || trim() == '0') return '0.00';

      final double value = double.parse(trim());
      final absValue = value.abs();

      final NumberFormat formatter = NumberFormat.decimalPattern('en_IN')
        ..minimumFractionDigits = 1
        ..maximumFractionDigits = 2;

      String formatted = formatter.format(absValue);

      if (formatted.contains('.')) {
        final parts = formatted.split('.');
        final decimal = parts[1];
        if (decimal.length == 1) formatted = '${parts[0]}.${decimal}0';
      } else {
        formatted = '$formatted.00';
      }
      return formatted;
    } catch (e) {
      return this;
    }
  }

  /// Removes a leading '+' or '-'.
  String removeLeadingSign() {
    if (isEmpty) return this;
    if (startsWith('+') || startsWith('-')) return substring(1);
    return this;
  }

  /// Strips '%' and returns the absolute numeric value.
  double parsePercentValue() {
    final String cleanedValue = replaceAll('%', '').trim();
    return (double.tryParse(cleanedValue) ?? 0.0).abs();
  }

  /// Truncates (not rounds) to 2 decimal places.
  String toTwoDecimalPlaces() {
    if (isEmpty || !contains('.')) return this;
    final parts = split('.');
    final fractionalPart = parts.length > 1 ? parts[1] : '';
    final trimmedFraction = fractionalPart.length > 2
        ? fractionalPart.substring(0, 2)
        : fractionalPart;
    return '${parts[0]}.$trimmedFraction';
  }

  /// Best-effort parse into a [DateTime] across ISO and JS date shapes.
  DateTime? tryParseDate() {
    final String normalizedString = replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalizedString.isEmpty || normalizedString == '-') return null;

    try {
      return DateTime.parse(normalizedString);
    } catch (_) {}

    try {
      final String cleanedDateString = normalizedString
          .replaceAll(RegExp(r'\s*\([^)]+\)$'), '')
          .trim();
      if (cleanedDateString.isEmpty) return null;
      if (cleanedDateString.contains('GMT')) {
        return DateFormat(
          "EEE MMM dd yyyy HH:mm:ss 'GMT'Z",
        ).parse(cleanedDateString);
      } else {
        return DateFormat('EEE MMM dd yyyy HH:mm:ss').parse(cleanedDateString);
      }
    } catch (_) {}

    try {
      final String strippedGmt = normalizedString
          .replaceAll(RegExp(r'\s*GMT.*'), '')
          .trim();
      return DateFormat('EEE MMM dd yyyy HH:mm:ss').parse(strippedGmt);
    } catch (_) {}

    const List<String> commonFormats = [
      'dd MMM yyyy',
      'MMM dd, yyyy',
      'yyyy/MM/dd',
      'dd/MM/yyyy',
      'yyyy.MM.dd',
    ];
    for (final format in commonFormats) {
      try {
        return DateFormat(format).parse(normalizedString);
      } catch (_) {}
    }
    return null;
  }

  DateTime toDateTime() => tryParseDate() ?? DateTime.now();

  /// "2025-05-19 10:10:16" -> "19 May, 2025".
  String toFormattedDMY() {
    try {
      final dateTime = tryParseDate();
      if (dateTime == null) return this;
      return DateFormat('d MMM, yyyy').format(dateTime);
    } catch (e) {
      return this;
    }
  }

  /// -> "5 Jun".
  String toShortDate() {
    try {
      final dateTime = tryParseDate();
      if (dateTime == null) return this;
      return DateFormat('d MMM').format(dateTime);
    } catch (e) {
      return this;
    }
  }

  /// -> "10:10am".
  String toShortTime() {
    try {
      final dateTime = tryParseDate();
      if (dateTime == null) return '';
      return DateFormat('h:mma').format(dateTime).toLowerCase();
    } catch (e) {
      return '';
    }
  }

  /// Extracts the "HH:MM:SS" part from "YYYY-MM-DD HH:MM:SS".
  String? extractTime() {
    try {
      final parts = trim().split(' ');
      if (parts.length >= 2) return parts[1];
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Extracted time in 12-hour format with AM/PM.
  String? extractTime12Hour() {
    try {
      final timeString = extractTime();
      if (timeString != null) {
        final timeParts = timeString.split(':');
        if (timeParts.length >= 3) {
          int hour = int.parse(timeParts[0]);
          final minute = timeParts[1];
          final second = timeParts[2];
          final String period = hour >= 12 ? 'PM' : 'AM';
          hour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
          return '$hour:$minute:$second $period';
        }
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// -> "d MMM yyyy".
  String formatToDMY() {
    try {
      return DateFormat('d MMM yyyy').format(toDateTime());
    } catch (e) {
      return this;
    }
  }

  /// "2025-05-19 10:10:16" -> "10:10 AM".
  String toFormattedTime() {
    try {
      return DateFormat('hh:mm a').format(DateTime.parse(this));
    } catch (e) {
      return this;
    }
  }

  /// Converts "10 Apr 2025" -> "2025-04-10" (formats configurable).
  String toIsoDateFormat({
    String fromFormat = 'dd MMM yyyy',
    String toFormat = 'yyyy-MM-dd',
  }) {
    try {
      final date = DateFormat(fromFormat).parse(this);
      return DateFormat(toFormat).format(date);
    } catch (e) {
      return '';
    }
  }

  /// Converts "Aug 30, 2025" -> "2025-08-30".
  String toIsoDateFormatYMD({
    String fromFormat = 'MMM dd, yyyy',
    String toFormat = 'yyyy-MM-dd',
  }) {
    try {
      final date = DateFormat(fromFormat).parse(this);
      return DateFormat(toFormat).format(date);
    } catch (e) {
      return '';
    }
  }
}
