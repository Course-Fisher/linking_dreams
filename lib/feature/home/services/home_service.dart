import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class HomeService {
  Future<Result<List<BannerModel>>> fetchBanners();
  Future<Result<List<CategoryModel>>> fetchCategories();
  Future<Result<List<CourseModel>>> fetchRecommended();
  Future<Result<List<CourseModel>>> fetchPopular();

  /// Featured/highlighted courses for the large-photo "Featured courses" rail.
  /// Fetches the `/courses` list and keeps the ones flagged `isFeatured` —
  /// no server-side filter.
  Future<Result<List<CourseModel>>> fetchFeatured();

  /// `GET /courses/showcase` — the Home rails as the admin configured them,
  /// scoped to [categoryId] when the student picked a chip. Falls back to the
  /// older per-rail endpoints when the showcase endpoint isn't available.
  Future<Result<ShowcaseModel>> fetchShowcase({int? categoryId});

  /// `GET /instructors/:id` — a single instructor's full profile, including
  /// their embedded `courses`.
  Future<Result<InstructorModel>> fetchInstructor(String id);

  /// `GET /courses/:id/preview` — full course detail: sections with their
  /// lessons, instructors, rating breakdown, and `myEnrollmentStatus` for the
  /// caller. Fails with a 404-mapped [Failure] if not found/unpublished.
  Future<Result<CourseModel>> fetchCourseDetail(int id);

  /// `GET /courses/:id/related` — "Students also bought". Split out of the
  /// detail payload, so it loads alongside it and fails independently.
  Future<Result<List<CourseModel>>> fetchRelatedCourses(int id);

  /// `GET /courses/:id/modules` — the curriculum as cohort modules (live +
  /// recorded classes), grouped by `bundleId`, each with its own `isUnlocked`.
  Future<Result<List<CourseModuleModel>>> fetchCourseModules(int id);

  /// `GET /courses/:courseId/modules/:moduleId` — get detailed info for a single
  /// module, containing fields like `joinClassUrl` and `recordedClassUrl`.
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  });

  /// `GET /courses/:id/modules/bundles` — installment bundles for the course.
  /// Each bundle groups modules that can be purchased together at a set price.
  Future<Result<List<CourseBundleModel>>> fetchCourseBundles(int id);

  /// `POST /courses/:courseId/modules/:moduleId/respond` — records that the
  /// student acted on a promo `offer` module.
  Future<Result<ModuleOfferResponse>> respondToOffer({
    required int courseId,
    required int moduleId,
    String? choiceId,
  });

  /// `GET /courses` — browse/search published courses.
  Future<Result<List<CourseModel>>> searchCourses({
    String? search,
    int? categoryId,
    bool? isFeatured,
    CourseLevel? level,
    CourseType? type,
    String? sortBy,
    double? minPrice,
    double? maxPrice,
    double? minRating,
    int page = 1,
    int limit = 10,
  });
}
