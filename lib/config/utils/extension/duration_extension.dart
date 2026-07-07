extension DurationExtension on Duration {
  /// Human-friendly elapsed string: "45 sec", "3 hr 12 min", "2 days 4 hr".
  String displayDiff() {
    final days = inDays;
    final hours = inHours.remainder(24);
    final minutes = inMinutes.remainder(60);
    final seconds = inSeconds.remainder(60);

    if (inSeconds < 60) {
      return '$seconds sec';
    } else if (days > 0) {
      return "$days day${days > 1 ? 's' : ''} $hours hr";
    } else if (hours > 0) {
      return "$hours hr ${seconds > 0 ? minutes + 1 : minutes} min";
    } else {
      return "${seconds > 0 ? minutes + 1 : minutes} min";
    }
  }
}
