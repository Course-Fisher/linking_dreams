import 'notification_target.dart';
import 'notification_type.dart';

/// One notification in the *user shape* — what `GET /notifications`,
/// `GET /notifications/:id` and the SSE `event: notification` all return.
///
/// Two of its fields are **computed server-side** and are the only ones the app
/// may route on: [target] (`{ type, id, courseId }`) and [deepLink]. The raw
/// `targetType` / `targetCourseId` columns are null for every type except
/// `class_cancelled`, and [relatedId] means something different per [type] — so
/// neither is safe to navigate from. See [NotificationTarget].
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
    this.target,
    this.deepLink,
  });

  final int id;

  /// The parsed type; [NotificationType.unknown] for a value this build
  /// doesn't know about.
  final NotificationType type;

  /// The exact string the server sent. Kept so an unknown type still round-trips
  /// through filters and is readable in logs.
  final String rawType;

  /// The id of whatever the notification is about, interpreted through [type].
  /// Shown/logged only — [target] is what navigation uses.
  final int? relatedId;
  final String message;
  final String? imageUrl;
  final bool isRead;
  final DateTime createdAt;

  /// The server-computed destination, or null when there's no natural one — a
  /// tap should then just open the notification list.
  ///
  /// This is the **only** routing input for in-app rows. Per the screen-mapping
  /// doc, [deepLink] exists for a different consumer (FCM push) and is never
  /// used to derive a row's destination.
  final NotificationTarget? target;

  /// The `deepLink` URL as the server sent it. Display/log/debug-inspector
  /// only — in-app navigation ignores it entirely and switches on [target].
  final String? deepLink;

  /// Whether the **server** gave this notification a destination.
  ///
  /// Not the same as "the app can open it" — a `lesson` target with no
  /// `courseId` is well-formed but unreachable, because the lesson screens only
  /// exist inside a course shell. Ask `NotificationDeepLink.canOpen` for that;
  /// it's what the tap and the chevron both use.
  bool get hasTarget => target?.isResolvable ?? false;

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String? ?? '';
    final deepLink = (json['deepLink'] as String?)?.trim();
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
      // `target` alone decides routing — a missing target means "no
      // destination", full stop. Parsing `deepLink` here as a fallback would
      // re-create a second routing source the screen-mapping doc explicitly
      // forbids for in-app rows (`deepLink` belongs to the FCM consumer).
      target: NotificationTarget.fromJson(json['target']),
      deepLink: deepLink?.isEmpty ?? true ? null : deepLink,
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
      target: target,
      deepLink: deepLink,
    );
  }
}
