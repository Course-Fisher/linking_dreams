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

  /// `POST /courses/:courseId/reviews` — enrolled students only, one review
  /// per course (a duplicate comes back as `400`/`409`).
  Future<Result<ReviewModel>> submitReview(
    int courseId, {
    required int rating,
    String? comment,
  });

  /// `PATCH /courses/:courseId/reviews/:id` — edit your own review.
  Future<Result<ReviewModel>> updateReview(
    int courseId,
    int reviewId, {
    required int rating,
    String? comment,
  });

  /// `DELETE /courses/:courseId/reviews/:id` — delete your own review.
  Future<Result<void>> deleteReview(int courseId, int reviewId);

  /// `GET /courses/:id/announcements`.
  Future<Result<List<AnnouncementModel>>> fetchAnnouncements(int courseId);

  /// `GET /courses/:id/resources` — enrolled students only.
  Future<Result<List<ResourceModel>>> fetchResources(int courseId);
}
