import '../../../core/index.dart';
import '../models/index.dart';
import 'notification_payload_log.dart';
import 'notification_service.dart';

class NotificationServiceImpl implements NotificationService {
  const NotificationServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<NotificationPage>> fetchNotifications({
    required NotificationQuery query,
    int page = 1,
    int limit = 20,
  }) {
    return _apiClient.get<NotificationPage>(
      ApiEndpoints.notifications,
      queryParameters: query.toQueryParameters(page: page, limit: limit),
      // Capture the payload before parsing — the Dio logger truncates, and the
      // deep-link fields are the first thing to check when a tap goes nowhere.
      parser: (json) {
        NotificationPayloadLog.page(json);
        return NotificationPage.fromJson(json);
      },
    );
  }

  @override
  Future<Result<NotificationModel>> fetchNotification(int id) {
    return _apiClient.get<NotificationModel>(
      ApiEndpoints.notification(id),
      parser: (json) {
        NotificationPayloadLog.row(json, source: 'GET /notifications/$id');
        return NotificationModel.fromJson(json as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Result<NotificationFilters>> fetchFilters() {
    return _apiClient.get<NotificationFilters>(
      ApiEndpoints.notificationFilters,
      parser: NotificationFilters.fromJson,
    );
  }

  @override
  Future<Result<int>> fetchUnreadCount() {
    return _apiClient.get<int>(
      ApiEndpoints.unreadNotifications,
      parser: (json) => json is Map<String, dynamic>
          ? (json['unreadCount'] as num?)?.toInt() ?? 0
          : 0,
    );
  }

  @override
  Future<Result<NotificationModel>> markAsRead(int id) {
    return _apiClient.patch<NotificationModel>(
      ApiEndpoints.readNotification(id),
      parser: (json) =>
          NotificationModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<void>> markAllAsRead() {
    return _apiClient.patch<void>(
      ApiEndpoints.readAllNotifications,
      parser: (_) {},
    );
  }

  @override
  Future<Result<NotificationPreferences>> fetchPreferences() {
    return _apiClient.get<NotificationPreferences>(
      ApiEndpoints.notificationPreferences,
      parser: (json) =>
          NotificationPreferences.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<NotificationPreferences>> updatePreferences(
    NotificationPreferencesPatch patch,
  ) {
    return _apiClient.patch<NotificationPreferences>(
      ApiEndpoints.notificationPreferences,
      data: patch.toJson(),
      parser: (json) =>
          NotificationPreferences.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<void>> registerDeviceToken({
    required String token,
    required DevicePlatform platform,
  }) {
    return _apiClient.post<void>(
      ApiEndpoints.deviceTokens,
      data: {'token': token, 'platform': platform.wire},
      parser: (_) {},
    );
  }

  @override
  Future<Result<void>> unregisterDeviceToken(String token) {
    return _apiClient.delete<void>(
      ApiEndpoints.deviceToken(Uri.encodeComponent(token)),
      parser: (_) {},
    );
  }
}
