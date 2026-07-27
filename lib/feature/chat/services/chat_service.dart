import '../../../core/index.dart';
import '../models/index.dart';

/// The per-course chat room API (`Course chat` tag). Messages are paginated
/// (page 1 = most recent); the room tracks a per-user read marker.
abstract interface class ChatService {
  /// `GET /courses/:id/chat/messages` — one page of messages.
  Future<Result<List<ChatMessageModel>>> fetchMessages(
    int courseId, {
    int page = 1,
    int limit = 30,
  });

  /// `POST /courses/:id/chat/messages` — send a message, optionally quoting
  /// [parentId]. Returns the created message.
  Future<Result<ChatMessageModel>> sendMessage(
    int courseId, {
    required String body,
    int? parentId,
  });

  /// `PATCH /courses/:id/chat/messages/:messageId` — edit body.
  Future<Result<ChatMessageModel>> updateMessage(
    int courseId,
    int messageId, {
    required String body,
  });

  /// `DELETE /courses/:id/chat/messages/:messageId`.
  Future<Result<bool>> deleteMessage(int courseId, int messageId);

  /// `POST /courses/:id/chat/read` — move the read marker forward.
  Future<Result<bool>> markRead(int courseId, int lastReadMessageId);

  /// `GET /courses/:id/chat/unread` — unread count for this room.
  Future<Result<int>> unreadCount(int courseId);

  /// `GET /courses/:id/chat/members` — one page of room members.
  Future<Result<List<ChatMemberModel>>> fetchMembers(
    int courseId, {
    int page = 1,
    int limit = 50,
  });
}
