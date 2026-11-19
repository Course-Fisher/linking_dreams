import '../../../core/index.dart';
import '../models/index.dart';

/// The course forum API (`Course forums` tag): threads (Q&A / discussions /
/// announcements) with voting, replies, accepted answers and reports.
abstract interface class ForumService {
  /// `GET /courses/:id/forum/threads` — one page of threads, filtered/sorted.
  Future<Result<List<ForumThreadModel>>> fetchThreads(
    int courseId, {
    int page = 1,
    int limit = 15,
    ForumThreadType? type,
    ForumSort sort = ForumSort.latest,
    String? search,
  });

  /// `GET /forum/threads/:id` — the thread with its posts embedded.
  Future<Result<ForumThreadModel>> fetchThread(int threadId);

  /// `POST /courses/:id/forum/threads` — create a thread.
  Future<Result<ForumThreadModel>> createThread(
    int courseId, {
    required ForumThreadType type,
    required String title,
    required String body,
    int? sectionId,
    int? lessonId,
  });

  /// `PATCH /forum/threads/:id` — edit the caller's thread.
  Future<Result<ForumThreadModel>> updateThread(
    int threadId, {
    String? title,
    String? body,
    ForumThreadType? type,
  });

  /// `DELETE /forum/threads/:id`.
  Future<Result<bool>> deleteThread(int threadId);

  /// `POST`/`DELETE /forum/threads/:id/vote` — [up] toggles the upvote on.
  Future<Result<bool>> voteThread(int threadId, {required bool up});

  /// `POST /forum/threads/:id/report`.
  Future<Result<bool>> reportThread(
    int threadId, {
    required ForumReportReason reason,
    String? details,
  });

  /// `POST /forum/threads/:id/posts` — add a reply, optionally to [parentId].
  Future<Result<ForumPostModel>> createPost(
    int threadId, {
    required String body,
    int? parentId,
  });

  /// `PATCH /forum/posts/:id` — edit a reply and/or (thread author) mark it as
  /// the accepted answer.
  Future<Result<ForumPostModel>> updatePost(
    int postId, {
    String? body,
    bool? isAnswer,
  });

  /// `DELETE /forum/posts/:id`.
  Future<Result<bool>> deletePost(int postId);

  /// `POST`/`DELETE /forum/posts/:id/vote`.
  Future<Result<bool>> votePost(int postId, {required bool up});

  /// `POST /forum/posts/:id/report`.
  Future<Result<bool>> reportPost(
    int postId, {
    required ForumReportReason reason,
    String? details,
  });
}
