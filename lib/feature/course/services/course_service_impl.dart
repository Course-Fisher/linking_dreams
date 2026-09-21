import '../../../core/index.dart';
import '../models/index.dart';
import 'course_service.dart';

class CourseServiceImpl implements CourseService {
  const CourseServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<SectionModel>>> fetchSections(
    int courseId, {
    String? search,
    int page = 1,
    int limit = 10,
  }) {
    return _apiClient.get<List<SectionModel>>(
      ApiEndpoints.courseSections(courseId),
      queryParameters: {'search': ?search, 'page': page, 'limit': limit},
      parser: (json) => parseJsonList(json, SectionModel.fromJson),
    );
  }

  @override
  Future<Result<SectionModel>> fetchSectionDetail(int courseId, int sectionId) {
    return _apiClient.get<SectionModel>(
      ApiEndpoints.courseSectionDetail(courseId, sectionId),
      parser: (json) => SectionModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<LessonSummary>>> fetchLessons(
    int sectionId, {
    String? search,
    int page = 1,
    int limit = 10,
  }) {
    return _apiClient.get<List<LessonSummary>>(
      ApiEndpoints.sectionLessons(sectionId),
      queryParameters: {'search': ?search, 'page': page, 'limit': limit},
      parser: (json) => parseJsonList(json, LessonSummary.fromJson),
    );
  }

  @override
  Future<Result<LessonModel>> fetchLessonDetail(int sectionId, int lessonId) {
    return _apiClient.get<LessonModel>(
      ApiEndpoints.lessonDetail(sectionId, lessonId),
      parser: (json) => LessonModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<ReviewModel>>> fetchReviews(
    int courseId, {
    int? rating,
    int page = 1,
    int limit = 10,
  }) {
    return _apiClient.get<List<ReviewModel>>(
      ApiEndpoints.courseReviews(courseId),
      queryParameters: {'rating': ?rating, 'page': page, 'limit': limit},
      parser: (json) => parseJsonList(json, ReviewModel.fromJson),
    );
  }

  @override
  Future<Result<ReviewModel>> submitReview(
    int courseId, {
    required int rating,
    String? comment,
  }) {
    return _apiClient.post<ReviewModel>(
      ApiEndpoints.courseReviews(courseId),
      data: _reviewBody(rating: rating, comment: comment),
      parser: _parseReview,
    );
  }

  @override
  Future<Result<ReviewModel>> updateReview(
    int courseId,
    int reviewId, {
    required int rating,
    String? comment,
  }) {
    return _apiClient.patch<ReviewModel>(
      ApiEndpoints.courseReview(courseId, reviewId),
      data: _reviewBody(rating: rating, comment: comment, keepEmpty: true),
      parser: _parseReview,
    );
  }

  @override
  Future<Result<void>> deleteReview(int courseId, int reviewId) {
    return _apiClient.delete<void>(
      ApiEndpoints.courseReview(courseId, reviewId),
      parser: (_) {},
    );
  }

  /// `comment` is optional on the API, so a `POST` with an empty box omits the
  /// key entirely rather than storing `""`. A `PATCH` ([keepEmpty]) does send
  /// it — there, an emptied box means "remove my comment", and omitting the
  /// key would leave the old text in place.
  Map<String, dynamic> _reviewBody({
    required int rating,
    String? comment,
    bool keepEmpty = false,
  }) {
    final trimmed = comment?.trim() ?? '';
    return {
      'rating': rating,
      if (keepEmpty || trimmed.isNotEmpty) 'comment': trimmed,
    };
  }

  /// Write responses come back either bare or wrapped in `{ data: … }`
  /// depending on the route, so unwrap before parsing.
  ReviewModel _parseReview(dynamic json) {
    final map = json is Map ? Map<String, dynamic>.from(json) : null;
    final body = map?['data'] ?? map?['review'] ?? map;
    return ReviewModel.fromJson(Map<String, dynamic>.from(body as Map));
  }

  @override
  Future<Result<List<AnnouncementModel>>> fetchAnnouncements(int courseId) {
    return _apiClient.get<List<AnnouncementModel>>(
      ApiEndpoints.courseAnnouncements(courseId),
      parser: (json) => parseJsonList(json, AnnouncementModel.fromJson),
    );
  }

  @override
  Future<Result<List<ResourceModel>>> fetchResources(int courseId) {
    return _apiClient.get<List<ResourceModel>>(
      ApiEndpoints.courseResources(courseId),
      parser: (json) => parseJsonList(json, ResourceModel.fromJson),
    );
  }
}
