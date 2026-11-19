import '../../../core/index.dart';
import '../models/index.dart';
import 'forum_service.dart';

class ForumServiceImpl implements ForumService {
  const ForumServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<ForumThreadModel>>> fetchThreads(
    int courseId, {
    int page = 1,
    int limit = 15,
    ForumThreadType? type,
    ForumSort sort = ForumSort.latest,
    String? search,
  }) {
    final trimmed = search?.trim();
    return _apiClient.get<List<ForumThreadModel>>(
      ApiEndpoints.courseForumThreads(courseId),
      queryParameters: {
        'page': page,
        'limit': limit,
        'sort': sort.apiValue,
        'type': ?type?.apiValue,
        if (trimmed != null && trimmed.isNotEmpty) 'search': trimmed,
      },
      parser: (json) => parseJsonList(json, ForumThreadModel.fromJson),
    );
  }

  @override
  Future<Result<ForumThreadModel>> fetchThread(int threadId) {
    return _apiClient.get<ForumThreadModel>(
      ApiEndpoints.forumThread(threadId),
      parser: (json) => ForumThreadModel.fromJson(_unwrap(json)),
    );
  }

  @override
  Future<Result<ForumThreadModel>> createThread(
    int courseId, {
    required ForumThreadType type,
    required String title,
    required String body,
    int? sectionId,
    int? lessonId,
  }) {
    return _apiClient.post<ForumThreadModel>(
      ApiEndpoints.courseForumThreads(courseId),
      data: {
        'type': type.apiValue,
        'title': title,
        'body': body,
        'sectionId': ?sectionId,
        'lessonId': ?lessonId,
      },
      parser: (json) => ForumThreadModel.fromJson(_unwrap(json)),
    );
  }

  @override
  Future<Result<ForumThreadModel>> updateThread(
    int threadId, {
    String? title,
    String? body,
    ForumThreadType? type,
  }) {
    return _apiClient.patch<ForumThreadModel>(
      ApiEndpoints.forumThread(threadId),
      data: {'title': ?title, 'body': ?body, 'type': ?type?.apiValue},
      parser: (json) => ForumThreadModel.fromJson(_unwrap(json)),
    );
  }

  @override
  Future<Result<bool>> deleteThread(int threadId) {
    return _apiClient.delete<bool>(
      ApiEndpoints.forumThread(threadId),
      parser: (_) => true,
    );
  }

  @override
  Future<Result<bool>> voteThread(int threadId, {required bool up}) {
    final path = ApiEndpoints.forumThreadVote(threadId);
    return up
        ? _apiClient.post<bool>(path, parser: (_) => true)
        : _apiClient.delete<bool>(path, parser: (_) => true);
  }

  @override
  Future<Result<bool>> reportThread(
    int threadId, {
    required ForumReportReason reason,
    String? details,
  }) {
    return _apiClient.post<bool>(
      ApiEndpoints.forumThreadReport(threadId),
      data: {'reason': reason.apiValue, 'details': ?details},
      parser: (_) => true,
    );
  }

  @override
  Future<Result<ForumPostModel>> createPost(
    int threadId, {
    required String body,
    int? parentId,
  }) {
    return _apiClient.post<ForumPostModel>(
      ApiEndpoints.forumThreadPosts(threadId),
      data: {'body': body, 'parentId': ?parentId},
      parser: (json) => ForumPostModel.fromJson(_unwrap(json)),
    );
  }

  @override
  Future<Result<ForumPostModel>> updatePost(
    int postId, {
    String? body,
    bool? isAnswer,
  }) {
    return _apiClient.patch<ForumPostModel>(
      ApiEndpoints.forumPost(postId),
      data: {'body': ?body, 'isAnswer': ?isAnswer},
      parser: (json) => ForumPostModel.fromJson(_unwrap(json)),
    );
  }

  @override
  Future<Result<bool>> deletePost(int postId) {
    return _apiClient.delete<bool>(
      ApiEndpoints.forumPost(postId),
      parser: (_) => true,
    );
  }

  @override
  Future<Result<bool>> votePost(int postId, {required bool up}) {
    final path = ApiEndpoints.forumPostVote(postId);
    return up
        ? _apiClient.post<bool>(path, parser: (_) => true)
        : _apiClient.delete<bool>(path, parser: (_) => true);
  }

  @override
  Future<Result<bool>> reportPost(
    int postId, {
    required ForumReportReason reason,
    String? details,
  }) {
    return _apiClient.post<bool>(
      ApiEndpoints.forumPostReport(postId),
      data: {'reason': reason.apiValue, 'details': ?details},
      parser: (_) => true,
    );
  }

  /// A create/patch endpoint may return the object bare or under `data`.
  static Map<String, dynamic> _unwrap(dynamic json) {
    if (json is Map<String, dynamic>) {
      final data = json['data'];
      return data is Map<String, dynamic> ? data : json;
    }
    return const {};
  }
}
