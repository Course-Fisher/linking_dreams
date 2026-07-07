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
  Future<Result<SectionModel>> fetchSectionDetail(
    int courseId,
    int sectionId,
  ) {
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
