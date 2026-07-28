import 'notification_type.dart';

/// The four per-user push switches from `GET /notifications/preferences`.
///
/// Every field defaults to **on** — a user who has never opened the settings
/// screen has all channels enabled, so an absent key means `true`, not `false`.
///
/// These gate **push only**. A muted notification is still stored, still arrives
/// on the SSE stream and still shows in the list.
class NotificationPreferences {
  const NotificationPreferences({
    this.pushEnabled = true,
    this.courseUpdates = true,
    this.transactionUpdates = true,
    this.qaUpdates = true,
  });

  /// Master switch — off means no push at all, whatever the others say.
  final bool pushEnabled;
  final bool courseUpdates;
  final bool transactionUpdates;
  final bool qaUpdates;

  bool valueOf(NotificationPreferenceKey key) => switch (key) {
    NotificationPreferenceKey.courseUpdates => courseUpdates,
    NotificationPreferenceKey.transactionUpdates => transactionUpdates,
    NotificationPreferenceKey.qaUpdates => qaUpdates,
  };

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      pushEnabled: json['pushEnabled'] as bool? ?? true,
      courseUpdates: json['courseUpdates'] as bool? ?? true,
      transactionUpdates: json['transactionUpdates'] as bool? ?? true,
      qaUpdates: json['qaUpdates'] as bool? ?? true,
    );
  }

  NotificationPreferences copyWith({
    bool? pushEnabled,
    bool? courseUpdates,
    bool? transactionUpdates,
    bool? qaUpdates,
  }) {
    return NotificationPreferences(
      pushEnabled: pushEnabled ?? this.pushEnabled,
      courseUpdates: courseUpdates ?? this.courseUpdates,
      transactionUpdates: transactionUpdates ?? this.transactionUpdates,
      qaUpdates: qaUpdates ?? this.qaUpdates,
    );
  }

  NotificationPreferences withKey(NotificationPreferenceKey key, bool value) {
    return switch (key) {
      NotificationPreferenceKey.courseUpdates => copyWith(courseUpdates: value),
      NotificationPreferenceKey.transactionUpdates => copyWith(
        transactionUpdates: value,
      ),
      NotificationPreferenceKey.qaUpdates => copyWith(qaUpdates: value),
    };
  }
}

/// A partial update for `PATCH /notifications/preferences`.
///
/// The endpoint takes *any subset* of the four booleans and leaves the rest
/// alone, so this only serialises the fields that were actually set — sending
/// the whole object would clobber a switch another device just changed.
class NotificationPreferencesPatch {
  const NotificationPreferencesPatch({
    this.pushEnabled,
    this.courseUpdates,
    this.transactionUpdates,
    this.qaUpdates,
  });

  /// A patch that flips exactly one category switch.
  factory NotificationPreferencesPatch.key(
    NotificationPreferenceKey key,
    bool value,
  ) {
    return switch (key) {
      NotificationPreferenceKey.courseUpdates => NotificationPreferencesPatch(
        courseUpdates: value,
      ),
      NotificationPreferenceKey.transactionUpdates =>
        NotificationPreferencesPatch(transactionUpdates: value),
      NotificationPreferenceKey.qaUpdates => NotificationPreferencesPatch(
        qaUpdates: value,
      ),
    };
  }

  final bool? pushEnabled;
  final bool? courseUpdates;
  final bool? transactionUpdates;
  final bool? qaUpdates;

  Map<String, dynamic> toJson() => {
    if (pushEnabled != null) 'pushEnabled': pushEnabled,
    if (courseUpdates != null) 'courseUpdates': courseUpdates,
    if (transactionUpdates != null) 'transactionUpdates': transactionUpdates,
    if (qaUpdates != null) 'qaUpdates': qaUpdates,
  };
}
