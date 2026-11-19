import 'forum_author.dart';
import 'forum_enums.dart';
import 'forum_post_model.dart';

/// A forum thread (`/courses/:id/forum/threads`). The list endpoint returns the
/// summary; the detail endpoint (`/forum/threads/:id`) additionally embeds
/// [posts]. Response shapes are undocumented, so [fromJson] is tolerant.
class ForumThreadModel {
  const ForumThreadModel({
    required this.id,
    required this.title,
    this.body = '',
    this.type = ForumThreadType.discussion,
    this.author = const ForumAuthor(),
    this.voteCount = 0,
    this.hasVoted = false,
    this.replyCount = 0,
    this.isAnswered = false,
    this.isPinned = false,
    this.isLocked = false,
    this.sectionId,
    this.lessonId,
    this.createdAt,
    this.editedAt,
    this.isMineFlag,
    this.posts = const [],
  });

  final int id;
  final String title;
  final String body;
  final ForumThreadType type;
  final ForumAuthor author;

  final int voteCount;
  final bool hasVoted;

  /// Number of replies (posts) on the thread.
  final int replyCount;

  /// A `question` thread with an accepted answer.
  final bool isAnswered;
  final bool isPinned;
  final bool isLocked;

  final int? sectionId;
  final int? lessonId;

  final DateTime? createdAt;
  final DateTime? editedAt;
  final bool? isMineFlag;

  /// Replies, only present on the detail payload (top-level; nested ones hang
  /// off each post's `replies`).
  final List<ForumPostModel> posts;

  bool get isEdited => editedAt != null;
  bool get isQuestion => type == ForumThreadType.question;

  factory ForumThreadModel.fromJson(Map<String, dynamic> json) {
    final rawPosts = json['posts'] ?? json['replies'] ?? json['comments'];
    final posts = rawPosts is List
        ? rawPosts
              .whereType<Map<String, dynamic>>()
              .map(ForumPostModel.fromJson)
              .toList()
        : const <ForumPostModel>[];

    return ForumThreadModel(
      id: _int(json['id']) ?? 0,
      title: _str(json['title']) ?? _str(json['subject']) ?? '',
      body:
          _str(json['body']) ??
          _str(json['content']) ??
          _str(json['description']) ??
          '',
      type: ForumThreadType.fromJson(json['type']),
      author: ForumAuthor.fromParent(json),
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
      replyCount:
          _int(json['replyCount']) ??
          _int(json['postsCount']) ??
          _int(json['postCount']) ??
          _int(json['repliesCount']) ??
          _int(json['answersCount']) ??
          (posts.isNotEmpty ? posts.length : 0),
      isAnswered:
          json['isAnswered'] == true ||
          json['isResolved'] == true ||
          json['hasAcceptedAnswer'] == true ||
          json['answered'] == true,
      isPinned: json['isPinned'] == true || json['pinned'] == true,
      isLocked: json['isLocked'] == true || json['locked'] == true,
      sectionId: _int(json['sectionId']),
      lessonId: _int(json['lessonId']),
      createdAt: _date(json['createdAt']),
      editedAt: (json['isEdited'] == true || json['edited'] == true)
          ? (_date(json['editedAt']) ?? _date(json['updatedAt']))
          : _date(json['editedAt']),
      isMineFlag:
          _bool(json['isMine']) ??
          _bool(json['mine']) ??
          _bool(json['isOwn']) ??
          _bool(json['isAuthor']),
      posts: posts,
    );
  }

  ForumThreadModel copyWith({
    String? title,
    String? body,
    ForumThreadType? type,
    int? voteCount,
    bool? hasVoted,
    int? replyCount,
    bool? isAnswered,
    DateTime? editedAt,
    List<ForumPostModel>? posts,
  }) {
    return ForumThreadModel(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      author: author,
      voteCount: voteCount ?? this.voteCount,
      hasVoted: hasVoted ?? this.hasVoted,
      replyCount: replyCount ?? this.replyCount,
      isAnswered: isAnswered ?? this.isAnswered,
      isPinned: isPinned,
      isLocked: isLocked,
      sectionId: sectionId,
      lessonId: lessonId,
      createdAt: createdAt,
      editedAt: editedAt ?? this.editedAt,
      isMineFlag: isMineFlag,
      posts: posts ?? this.posts,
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
