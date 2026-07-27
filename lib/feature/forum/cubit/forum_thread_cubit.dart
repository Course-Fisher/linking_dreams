import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'forum_thread_state.dart';

/// Drives a single thread's detail screen: loads the thread + replies, posts
/// new replies (optionally nested), toggles upvotes on the thread and posts,
/// lets the thread author accept an answer, and edits/deletes/reports content.
/// Replies are kept as a two-level tree (top-level posts → their child replies).
class ForumThreadCubit extends AppCubit<ForumThreadState> {
  ForumThreadCubit(this._service) : super(const ForumThreadState());

  final ForumService _service;

  int _threadId = 0;

  /// [seed] (a thread summary from the list) renders instantly while the full
  /// thread + posts load.
  Future<void> load(
    int threadId, {
    String currentUserId = '',
    ForumThreadModel? seed,
  }) async {
    _threadId = threadId;
    emit(
      ForumThreadState(
        status: seed != null
            ? ForumThreadStatus.success
            : ForumThreadStatus.loading,
        thread: seed,
        currentUserId: currentUserId,
      ),
    );

    final result = await _service.fetchThread(threadId);
    if (isClosed) return;
    switch (result) {
      case Success(:final data):
        safeEmit(
          state.copyWith(
            status: ForumThreadStatus.success,
            thread: data,
            posts: _buildTree(data.posts),
          ),
        );
      case ResultFailure(:final failure):
        // Keep the seed visible if we had one; only hard-fail a cold load.
        if (state.thread != null) return;
        safeEmit(
          state.copyWith(status: ForumThreadStatus.failure, failure: failure),
        );
    }
  }

  Future<void> retry() => load(_threadId, currentUserId: state.currentUserId);

  /// Posts a reply (a top-level reply, or a nested one when [replyingTo] is set
  /// or [editingPost] applies an edit instead). Returns false so the caller can
  /// surface a snackbar.
  Future<bool> submitReply(String text) async {
    final body = text.trim();
    if (body.isEmpty || state.isPosting) return false;

    final editing = state.editingPost;
    safeEmit(state.copyWith(isPosting: true));

    if (editing != null) {
      final result = await _service.updatePost(editing.id, body: body);
      if (isClosed) return false;
      switch (result) {
        case Success(:final data):
          _applyPostChange(editing.id, (p) => p.copyWith(body: data.body));
          safeEmit(state.copyWith(isPosting: false, clearEditingPost: true));
          return true;
        case ResultFailure():
          safeEmit(state.copyWith(isPosting: false));
          return false;
      }
    }

    final result = await _service.createPost(
      _threadId,
      body: body,
      parentId: state.replyingTo?.id,
    );
    if (isClosed) return false;
    switch (result) {
      case Success(:final data):
        final flat = [..._flatten(state.posts), data];
        safeEmit(
          state.copyWith(
            posts: _buildTree(flat),
            thread: state.thread?.copyWith(
              replyCount: (state.thread!.replyCount) + 1,
            ),
            isPosting: false,
            clearReplyingTo: true,
          ),
        );
        return true;
      case ResultFailure():
        safeEmit(state.copyWith(isPosting: false));
        return false;
    }
  }

  Future<void> toggleThreadVote() async {
    final thread = state.thread;
    if (thread == null) return;
    final up = !thread.hasVoted;
    safeEmit(state.copyWith(thread: _voted(thread, up)));
    final result = await _service.voteThread(thread.id, up: up);
    if (isClosed) return;
    if (result.isFailure) safeEmit(state.copyWith(thread: thread));
  }

  Future<void> togglePostVote(ForumPostModel post) async {
    final up = !post.hasVoted;
    _applyPostChange(
      post.id,
      (p) => p.copyWith(
        hasVoted: up,
        voteCount: (p.voteCount + (up ? 1 : -1)).clamp(0, 1 << 31),
      ),
    );
    final result = await _service.votePost(post.id, up: up);
    if (isClosed) return;
    if (result.isFailure) _applyPostChange(post.id, (_) => post);
  }

  /// Thread author accepts (or clears) a reply as the answer. Only one answer
  /// at a time, so any previous accepted reply is cleared locally.
  Future<void> toggleAnswer(ForumPostModel post) async {
    final accept = !post.isAnswer;
    final result = await _service.updatePost(post.id, isAnswer: accept);
    if (isClosed) return;
    if (result.isFailure) return;
    final flat = _flatten(state.posts)
        .map(
          (p) => p.id == post.id
              ? p.copyWith(isAnswer: accept)
              : (accept && p.isAnswer ? p.copyWith(isAnswer: false) : p),
        )
        .toList();
    safeEmit(
      state.copyWith(
        posts: _buildTree(flat),
        thread: state.thread?.copyWith(isAnswered: accept),
      ),
    );
  }

  /// Deletes the whole thread (author only). The screen pops on success.
  Future<bool> deleteThread() async {
    final thread = state.thread;
    if (thread == null) return false;
    final result = await _service.deleteThread(thread.id);
    return result.isSuccess;
  }

  Future<bool> deletePost(ForumPostModel post) async {
    final result = await _service.deletePost(post.id);
    if (isClosed) return false;
    if (result.isFailure) return false;
    _applyPostChange(post.id, (p) => p.copyWith(isDeleted: true, body: ''));
    return true;
  }

  Future<bool> reportPost(
    ForumPostModel post,
    ForumReportReason reason, {
    String? details,
  }) async {
    final result = await _service.reportPost(
      post.id,
      reason: reason,
      details: details,
    );
    return result.isSuccess;
  }

  Future<bool> reportThread(ForumReportReason reason, {String? details}) async {
    final thread = state.thread;
    if (thread == null) return false;
    final result = await _service.reportThread(
      thread.id,
      reason: reason,
      details: details,
    );
    return result.isSuccess;
  }

  void startReply(ForumPostModel post) =>
      safeEmit(state.copyWith(replyingTo: post, clearEditingPost: true));

  void startEditPost(ForumPostModel post) =>
      safeEmit(state.copyWith(editingPost: post, clearReplyingTo: true));

  void cancelComposerAction() =>
      safeEmit(state.copyWith(clearReplyingTo: true, clearEditingPost: true));

  // ── internals ────────────────────────────────────────────────────────────

  ForumThreadModel _voted(ForumThreadModel t, bool up) => t.copyWith(
    hasVoted: up,
    voteCount: (t.voteCount + (up ? 1 : -1)).clamp(0, 1 << 31),
  );

  /// Apply [change] to the post with [id] wherever it sits (top-level or nested)
  /// and re-emit.
  void _applyPostChange(
    int id,
    ForumPostModel Function(ForumPostModel) change,
  ) {
    final flat = _flatten(
      state.posts,
    ).map((p) => p.id == id ? change(p) : p).toList();
    safeEmit(state.copyWith(posts: _buildTree(flat)));
  }

  /// Flatten the two-level tree back to a single list (parents + their replies).
  static List<ForumPostModel> _flatten(List<ForumPostModel> tree) {
    final out = <ForumPostModel>[];
    for (final p in tree) {
      out.add(p);
      out.addAll(p.replies);
    }
    return out;
  }

  /// Group a flat post list into top-level posts each carrying their direct
  /// child replies. Deeper nesting is collapsed to the nearest top-level
  /// ancestor. Top-level sorted answer-first → most-voted → oldest; replies
  /// oldest-first.
  static List<ForumPostModel> _buildTree(List<ForumPostModel> flat) {
    final byId = {for (final p in flat) p.id: p};
    final topLevel = <ForumPostModel>[];
    final childrenOf = <int, List<ForumPostModel>>{};

    int? topAncestor(ForumPostModel p) {
      var current = p;
      var guard = 0;
      while (current.parentId != null && guard++ < 20) {
        final parent = byId[current.parentId];
        if (parent == null) break;
        if (parent.parentId == null) return parent.id;
        current = parent;
      }
      return current.parentId;
    }

    for (final p in flat) {
      if (p.parentId == null) {
        topLevel.add(p);
      } else {
        final anchor = topAncestor(p) ?? p.parentId!;
        (childrenOf[anchor] ??= []).add(p);
      }
    }

    int byNewestReply(ForumPostModel a, ForumPostModel b) =>
        (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));

    final result = topLevel.map((p) {
      final kids = (childrenOf[p.id] ?? [])..sort(byNewestReply);
      return p.copyWith(replies: kids);
    }).toList();

    result.sort((a, b) {
      if (a.isAnswer != b.isAnswer) return a.isAnswer ? -1 : 1;
      if (a.voteCount != b.voteCount) return b.voteCount.compareTo(a.voteCount);
      return (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));
    });
    return result;
  }
}
