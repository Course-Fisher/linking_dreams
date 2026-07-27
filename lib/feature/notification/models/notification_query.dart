import 'notification_type.dart';

/// The filter the notifications list is currently showing, and the query string
/// it turns into.
///
/// `type` is repeatable (`?type=enrollment&type=announcement`) — Dio's default
/// `ListFormat.multi` encodes a `List` exactly that way. `category` intersects
/// with `type` server-side when both are present.
class NotificationQuery {
  const NotificationQuery({this.isRead, this.category, this.types = const {}});

  /// `true`/`false` to filter read state; null shows everything.
  final bool? isRead;

  final NotificationCategory? category;
  final Set<NotificationType> types;

  bool get isDefault => isRead == null && category == null && types.isEmpty;

  /// True when only unread notifications are being shown.
  bool get unreadOnly => isRead == false;

  NotificationQuery copyWith({
    bool? isRead,
    NotificationCategory? category,
    Set<NotificationType>? types,
    bool clearIsRead = false,
    bool clearCategory = false,
  }) {
    return NotificationQuery(
      isRead: clearIsRead ? null : (isRead ?? this.isRead),
      category: clearCategory ? null : (category ?? this.category),
      types: types ?? this.types,
    );
  }

  /// Toggles the "unread only" chip.
  NotificationQuery toggleUnreadOnly() =>
      unreadOnly ? copyWith(clearIsRead: true) : copyWith(isRead: false);

  /// Selecting the active category again clears it (chips behave as a radio
  /// group you can also switch off).
  NotificationQuery toggleCategory(NotificationCategory value) =>
      category == value
      ? copyWith(clearCategory: true)
      : copyWith(category: value);

  NotificationQuery toggleType(NotificationType value) {
    final next = {...types};
    if (!next.remove(value)) next.add(value);
    return copyWith(types: next);
  }

  Map<String, dynamic> toQueryParameters({
    required int page,
    required int limit,
  }) {
    return {
      'page': page,
      'limit': limit,
      if (isRead != null) 'isRead': isRead,
      if (category != null) 'category': category!.wire,
      if (types.isNotEmpty) 'type': [for (final type in types) type.wire],
    };
  }
}
