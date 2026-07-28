import 'notification_type.dart';

/// One notification in the *user shape* — what `GET /notifications`,
/// `GET /notifications/:id` and the SSE `event: notification` all return.
///
/// [relatedId] is the id of whatever the notification is about (a course, a
/// transaction, a question…), interpreted through [type] — that pair is what
/// deep-linking uses. It may be null for notifications that point nowhere.
class NotificationModel {
  const NotificationModel({
    required this.id,
    required this.type,
    required this.rawType,
    required this.message,
    required this.isRead,
    required this.createdAt,
    this.relatedId,
    this.imageUrl,
  });

  final int id;

  /// The parsed type; [NotificationType.unknown] for a value this build
  /// doesn't know about.
  final NotificationType type;

  /// The exact string the server sent. Kept so an unknown type still round-trips
  /// through filters and is readable in logs.
  final String rawType;

  final int? relatedId;
  final String message;
  final String? imageUrl;
  final bool isRead;
  final DateTime createdAt;

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String? ?? '';
    return NotificationModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: NotificationType.fromWire(rawType),
      rawType: rawType,
      relatedId: (json['relatedId'] as num?)?.toInt(),
      message: json['message'] as String? ?? '',
      imageUrl: (json['imageUrl'] as String?)?.trim().isEmpty ?? true
          ? null
          : json['imageUrl'] as String,
      isRead: json['isRead'] as bool? ?? false,
      // A malformed/absent timestamp must not sink the whole page — fall back
      // to "now" so the row still renders in the newest-first list.
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }

  NotificationModel copyWith({bool? isRead}) {
    return NotificationModel(
      id: id,
      type: type,
      rawType: rawType,
      relatedId: relatedId,
      message: message,
      imageUrl: imageUrl,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }
}
