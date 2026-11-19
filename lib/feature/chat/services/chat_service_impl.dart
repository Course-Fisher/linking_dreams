import '../../../core/index.dart';
import '../models/index.dart';
import 'chat_service.dart';

class ChatServiceImpl implements ChatService {
  const ChatServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<ChatMessageModel>>> fetchMessages(
    int courseId, {
    int page = 1,
    int limit = 30,
  }) {
    return _apiClient.get<List<ChatMessageModel>>(
      ApiEndpoints.courseChatMessages(courseId),
      queryParameters: {'page': page, 'limit': limit},
      parser: (json) => parseJsonList(json, ChatMessageModel.fromJson),
    );
  }

  @override
  Future<Result<ChatMessageModel>> sendMessage(
    int courseId, {
    required String body,
    int? parentId,
  }) {
    return _apiClient.post<ChatMessageModel>(
      ApiEndpoints.courseChatMessages(courseId),
      data: {'body': body, 'parentId': ?parentId},
      parser: (json) => ChatMessageModel.fromJson(_unwrap(json)),
    );
  }

  @override
  Future<Result<ChatMessageModel>> updateMessage(
    int courseId,
    int messageId, {
    required String body,
  }) {
    return _apiClient.patch<ChatMessageModel>(
      ApiEndpoints.courseChatMessage(courseId, messageId),
      data: {'body': body},
      parser: (json) => ChatMessageModel.fromJson(_unwrap(json)),
    );
  }

  @override
  Future<Result<bool>> deleteMessage(int courseId, int messageId) {
    return _apiClient.delete<bool>(
      ApiEndpoints.courseChatMessage(courseId, messageId),
      parser: (_) => true,
    );
  }

  @override
  Future<Result<bool>> markRead(int courseId, int lastReadMessageId) {
    return _apiClient.post<bool>(
      ApiEndpoints.courseChatRead(courseId),
      data: {'lastReadMessageId': lastReadMessageId},
      parser: (_) => true,
    );
  }

  @override
  Future<Result<int>> unreadCount(int courseId) {
    return _apiClient.get<int>(
      ApiEndpoints.courseChatUnread(courseId),
      parser: _parseCount,
    );
  }

  @override
  Future<Result<List<ChatMemberModel>>> fetchMembers(
    int courseId, {
    int page = 1,
    int limit = 50,
  }) {
    return _apiClient.get<List<ChatMemberModel>>(
      ApiEndpoints.courseChatMembers(courseId),
      queryParameters: {'page': page, 'limit': limit},
      parser: (json) => parseJsonList(json, ChatMemberModel.fromJson),
    );
  }

  /// The message endpoints may return the object bare or under `data`.
  static Map<String, dynamic> _unwrap(dynamic json) {
    if (json is Map<String, dynamic>) {
      final data = json['data'];
      return data is Map<String, dynamic> ? data : json;
    }
    return const {};
  }

  /// The unread endpoint's shape is undocumented — accept a bare number,
  /// `{ count }`/`{ unread }`/`{ unreadCount }`, or a paginated `{ meta.total }`.
  static int _parseCount(dynamic json) {
    if (json is num) return json.toInt();
    if (json is Map<String, dynamic>) {
      final v = json['count'] ?? json['unread'] ?? json['unreadCount'];
      if (v is num) return v.toInt();
      final meta = json['meta'];
      if (meta is Map && meta['total'] is num) {
        return (meta['total'] as num).toInt();
      }
    }
    return 0;
  }
}
