/// A member of a course's chat room — `GET /courses/:id/chat/members`.
/// Used only for the "N members" header, so [fromJson] stays minimal.
class ChatMemberModel {
  const ChatMemberModel({
    required this.id,
    this.name = '',
    this.image,
    this.role,
  });

  final String id;
  final String name;
  final String? image;
  final String? role;

  factory ChatMemberModel.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : json['student'] is Map<String, dynamic>
        ? json['student'] as Map<String, dynamic>
        : json;
    return ChatMemberModel(
      id: (user['id'] ?? json['userId'] ?? '').toString(),
      name: (user['name'] ?? user['fullName'] ?? '').toString(),
      image: (user['image'] ?? user['avatarUrl'] ?? user['avatar'])?.toString(),
      role: (user['role'] ?? user['accountType'] ?? json['role'])?.toString(),
    );
  }
}
