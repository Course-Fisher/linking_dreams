import 'forum_author.dart';

/// A reply within a thread (`POST /forum/threads/:id/posts`, edited via
/// `/forum/posts/:id`). Response shapes are undocumented, so [fromJson] is
/// tolerant. [replies] is populated client-side by grouping on [parentId].
class ForumPostModel {
  const ForumPostModel({
    required this.id,
    required this.body,
    this.author = const ForumAuthor(),
    this.parentId,
    this.isAnswer = false,
    this.voteCount = 0,
    this.hasVoted = false,
    this.createdAt,
    this.editedAt,
    this.isDeleted = false,
    this.isMineFlag,
    this.replies = const [],
  });

  final int id;
  final String body;
  final ForumAuthor author;
  final int? parentId;

  /// The thread author accepted this reply as the answer.
  final bool isAnswer;

  final int voteCount;
  final bool hasVoted;
  final DateTime? createdAt;
  final DateTime? editedAt;
  final bool isDeleted;
  final bool? isMineFlag;

  /// Direct child replies (built by the cubit from the flat list).
  final List<ForumPostModel> replies;

  bool get isEdited => editedAt != null;
  bool get isReply => parentId != null;

  factory ForumPostModel.fromJson(Map<String, dynamic> json) {
    return ForumPostModel(
      id: _int(json['id']) ?? 0,
      body:
          _str(json['body']) ??
          _str(json['content']) ??
          _str(json['message']) ??
          '',
      author: ForumAuthor.fromParent(json),
      parentId: _int(json['parentId']) ?? _int(json['replyToId']),
      isAnswer:
          json['isAnswer'] == true ||
          json['isAccepted'] == true ||
          json['accepted'] == true,
      voteCount:
          _int(json['voteCount']) ??
          _int(json['upvotes']) ??
          _int(json['votes']) ??
          _int(json['score']) ??
          0,
      hasVoted:
          json['hasVoted'] == true ||
          json['hasUpvoted'] == true ||
          json['isUpvoted'] == true ||
          json['voted'] == true,
      createdAt: _date(json['createdAt']),
      editedAt: (json['isEdited'] == true || json['edited'] == true)
          ? (_date(json['editedAt']) ?? _date(json['updatedAt']))
          : _date(json['editedAt']),
      isDeleted: json['isDeleted'] == true || json['deletedAt'] != null,
      isMineFlag:
          _bool(json['isMine']) ??
          _bool(json['mine']) ??
          _bool(json['isOwn']) ??
          _bool(json['isAuthor']),
    );
  }

  ForumPostModel copyWith({
    String? body,
    bool? isAnswer,
    int? voteCount,
    bool? hasVoted,
    DateTime? editedAt,
    bool? isDeleted,
    List<ForumPostModel>? replies,
  }) {
    return ForumPostModel(
      id: id,
      body: body ?? this.body,
      author: author,
      parentId: parentId,
      isAnswer: isAnswer ?? this.isAnswer,
      voteCount: voteCount ?? this.voteCount,
      hasVoted: hasVoted ?? this.hasVoted,
      createdAt: createdAt,
      editedAt: editedAt ?? this.editedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      isMineFlag: isMineFlag,
      replies: replies ?? this.replies,
    );
  }

  static int? _int(dynamic v) => v is int
      ? v
      : (v is num ? v.toInt() : (v is String ? int.tryParse(v) : null));

  static String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }

  static bool? _bool(dynamic v) => v is bool ? v : null;

  static DateTime? _date(dynamic v) =>
      v is String ? DateTime.tryParse(v) : null;
}
