import '../../../core/index.dart';
import '../models/index.dart';

/// The signed-in student's notification API (`/notifications/*`).
///
/// Every route needs a session; the bearer token is attached by `ApiInterceptor`
/// so nothing here deals with auth. Admin routes (create / broadcast / update /
/// delete) are deliberately absent — they're out of scope for the app.
abstract interface class NotificationService {
  /// `GET /notifications` — the caller's own notifications, newest first.
  Future<Result<NotificationPage>> fetchNotifications({
    required NotificationQuery query,
    int page = 1,
    int limit = 20,
  });

  /// `GET /notifications/:id` — a single notification. 404s if it isn't ours.
  Future<Result<NotificationModel>> fetchNotification(int id);

  /// `GET /notifications/filters` — the categories/types to offer as chips.
  Future<Result<NotificationFilters>> fetchFilters();

  /// `GET /notifications/unread` — `{ unreadCount }` for the bell badge.
  Future<Result<int>> fetchUnreadCount();

  /// `PATCH /notifications/:id/read` — returns the updated notification.
  Future<Result<NotificationModel>> markAsRead(int id);

  /// `PATCH /notifications/read-all` — marks every notification read.
  Future<Result<void>> markAllAsRead();

  /// `GET /notifications/preferences` — the four push switches.
  Future<Result<NotificationPreferences>> fetchPreferences();

  /// `PATCH /notifications/preferences` — sends only the changed switches.
  Future<Result<NotificationPreferences>> updatePreferences(
    NotificationPreferencesPatch patch,
  );

  /// `POST /notifications/device-tokens` — register this device for push.
  /// Upserts, so re-sending the same token is safe.
  Future<Result<void>> registerDeviceToken({
    required String token,
    required DevicePlatform platform,
  });

  /// `DELETE /notifications/device-tokens/:token` — stop push on this device.
  /// Only deletes a token owned by the caller.
  Future<Result<void>> unregisterDeviceToken(String token);
}
