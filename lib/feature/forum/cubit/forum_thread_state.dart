part of 'forum_thread_cubit.dart';

enum ForumThreadStatus { loading, success, failure }

/// State for a single thread + its replies. [posts] is the top-level reply list
/// with nested child replies attached (`post.replies`).
class ForumThreadState {
  const ForumThreadState({
    this.status = ForumThreadStatus.loading,
    this.thread,
    this.posts = const [],
    this.failure,
    this.currentUserId = '',
    this.isPosting = false,
    this.replyingTo,
    this.editingPost,
  });

  final ForumThreadStatus status;
  final ForumThreadModel? thread;
  final List<ForumPostModel> posts;
  final Failure? failure;
  final String currentUserId;

  final bool isPosting;

  /// The reply the composer is responding to (a nested reply), if any.
  final ForumPostModel? replyingTo;

  /// The post being edited in the composer, if any.
  final ForumPostModel? editingPost;

  bool get isMyThread =>
      thread != null &&
      (thread!.isMineFlag ??
          (thread!.author.id.isNotEmpty && thread!.author.id == currentUserId));

  bool isMyPost(ForumPostModel p) =>
      p.isMineFlag ?? (p.author.id.isNotEmpty && p.author.id == currentUserId);

  /// Only the thread's author may accept an answer, and only on questions.
  bool get canAcceptAnswers => isMyThread && (thread?.isQuestion ?? false);

  ForumThreadState copyWith({
    ForumThreadStatus? status,
    ForumThreadModel? thread,
    List<ForumPostModel>? posts,
    Failure? failure,
    String? currentUserId,
    bool? isPosting,
    ForumPostModel? replyingTo,
    bool clearReplyingTo = false,
    ForumPostModel? editingPost,
    bool clearEditingPost = false,
  }) {
    return ForumThreadState(
      status: status ?? this.status,
      thread: thread ?? this.thread,
      posts: posts ?? this.posts,
      failure: failure ?? this.failure,
      currentUserId: currentUserId ?? this.currentUserId,
      isPosting: isPosting ?? this.isPosting,
      replyingTo: clearReplyingTo ? null : (replyingTo ?? this.replyingTo),
      editingPost: clearEditingPost ? null : (editingPost ?? this.editingPost),
    );
  }
}
