import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class CourseService {
  /// `GET /courses/:id/sections`.
  Future<Result<List<SectionModel>>> fetchSections(
    int courseId, {
    String? search,
    int page = 1,
    int limit = 10,
  });

  /// `GET /courses/:courseId/sections/:id` — includes the section's lessons.
  Future<Result<SectionModel>> fetchSectionDetail(int courseId, int sectionId);

  /// `GET /sections/:sectionId/lessons`.
  Future<Result<List<LessonSummary>>> fetchLessons(
    int sectionId, {
    String? search,
    int page = 1,
    int limit = 10,
  });

  /// `GET /sections/:sectionId/lessons/:id` — access-gated; see [LessonModel].
  Future<Result<LessonModel>> fetchLessonDetail(int sectionId, int lessonId);

  /// `GET /courses/:id/reviews`.
  Future<Result<List<ReviewModel>>> fetchReviews(
    int courseId, {
    int? rating,
    int page = 1,
    int limit = 10,
  });

  /// `GET /courses/:id/announcements`.
  Future<Result<List<AnnouncementModel>>> fetchAnnouncements(int courseId);

  /// `GET /courses/:id/resources` — enrolled students only.
  Future<Result<List<ResourceModel>>> fetchResources(int courseId);
}
