/// A single message in a course's discussion room —
/// `GET/POST /courses/:id/chat/messages`.
///
/// The backend response shape isn't documented in the OpenAPI spec, so
/// [fromJson] is deliberately tolerant (like the course-detail parser): it
/// accepts several key spellings and a sender that is either a nested object
/// (`sender`/`user`/`author`/`student`) or flat `senderId`/`senderName` fields.
/// Everything but [id] and [body] is optional.
class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.body,
    this.senderId = '',
    this.senderName = '',
    this.senderImage,
    this.senderRole,
    this.parentId,
    this.parentBody,
    this.parentSenderName,
    this.createdAt,
    this.editedAt,
    this.isDeleted = false,
    this.isMineFlag,
  });

  final int id;
  final String body;

  /// Better-Auth user id of the author (string), used to detect "my" messages.
  final String senderId;
  final String senderName;
  final String? senderImage;

  /// e.g. `instructor` / `teacher` / `admin` — drives the role badge.
  final String? senderRole;

  /// Quote-reply target, if this message replies to another.
  final int? parentId;
  final String? parentBody;
  final String? parentSenderName;

  final DateTime? createdAt;
  final DateTime? editedAt;
  final bool isDeleted;

  /// Server-provided "this is mine" flag when present; otherwise the cubit
  /// falls back to comparing [senderId] against the signed-in user.
  final bool? isMineFlag;

  bool get isEdited => editedAt != null;

  bool get isFromStaff {
    final r = senderRole?.toLowerCase() ?? '';
    return r.contains('instructor') ||
        r.contains('teacher') ||
        r.contains('admin') ||
        r.contains('owner') ||
        r.contains('staff');
  }

  bool get isReply => parentId != null;

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    final sender =
        _mapOf(json['sender']) ??
        _mapOf(json['user']) ??
        _mapOf(json['author']) ??
        _mapOf(json['student']) ??
        _mapOf(json['member']);
    final parent = _mapOf(json['parent']) ?? _mapOf(json['replyTo']);
    final parentSender = parent == null
        ? null
        : (_mapOf(parent['sender']) ??
              _mapOf(parent['user']) ??
              _mapOf(parent['author']));

    return ChatMessageModel(
      id: _asInt(json['id']) ?? 0,
      body:
          _asString(json['body']) ??
          _asString(json['message']) ??
          _asString(json['content']) ??
          _asString(json['text']) ??
          '',
      senderId:
          _asString(sender?['id']) ??
          _asString(json['senderId']) ??
          _asString(json['userId']) ??
          _asString(json['authorId']) ??
          '',
      senderName:
          _asString(sender?['name']) ??
          _asString(sender?['fullName']) ??
          _asString(json['senderName']) ??
          _asString(json['authorName']) ??
          '',
      senderImage:
          _asString(sender?['image']) ??
          _asString(sender?['avatarUrl']) ??
          _asString(sender?['avatar']) ??
          _asString(sender?['photo']) ??
          _asString(json['senderImage']),
      senderRole:
          _asString(sender?['role']) ??
          _asString(sender?['accountType']) ??
          _asString(json['senderRole']) ??
          _asString(json['role']),
      parentId: _asInt(json['parentId']) ?? _asInt(json['replyToId']),
      parentBody:
          _asString(parent?['body']) ??
          _asString(parent?['message']) ??
          _asString(parent?['content']),
      parentSenderName:
          _asString(parentSender?['name']) ?? _asString(parent?['senderName']),
      createdAt: _asDate(json['createdAt']) ?? _asDate(json['sentAt']),
      editedAt: (json['isEdited'] == true || json['edited'] == true)
          ? (_asDate(json['editedAt']) ?? _asDate(json['updatedAt']))
          : _asDate(json['editedAt']),
      isDeleted:
          json['isDeleted'] == true ||
          json['deleted'] == true ||
          json['deletedAt'] != null,
      isMineFlag:
          _asBool(json['isMine']) ??
          _asBool(json['mine']) ??
          _asBool(json['isOwn']) ??
          _asBool(json['isAuthor']),
    );
  }

  ChatMessageModel copyWith({
    String? body,
    DateTime? editedAt,
    bool? isDeleted,
  }) {
    return ChatMessageModel(
      id: id,
      body: body ?? this.body,
      senderId: senderId,
      senderName: senderName,
      senderImage: senderImage,
      senderRole: senderRole,
      parentId: parentId,
      parentBody: parentBody,
      parentSenderName: parentSenderName,
      createdAt: createdAt,
      editedAt: editedAt ?? this.editedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      isMineFlag: isMineFlag,
    );
  }

  static Map<String, dynamic>? _mapOf(dynamic v) =>
      v is Map<String, dynamic> ? v : null;

  static int? _asInt(dynamic v) => v is int
      ? v
      : (v is num ? v.toInt() : (v is String ? int.tryParse(v) : null));

  static String? _asString(dynamic v) {
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }

  static bool? _asBool(dynamic v) => v is bool ? v : null;

  static DateTime? _asDate(dynamic v) =>
      v is String ? DateTime.tryParse(v) : null;
}
