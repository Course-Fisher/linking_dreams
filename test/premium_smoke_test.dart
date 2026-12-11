import 'dart:io';
// Headless smoke test for the new premium screens (My Learning + Wishlist).
//
// Swaps the network-backed services for fakes via the service locator, then
// builds each screen and asserts it renders its success layout without throwing
// (provider wiring, layout, premium widgets). Uses timed pumps rather than
// pumpAndSettle because the shimmer/heart animations never settle.
//
// The screens rely on BaseScaffoldWrapper, which needs both a ScreenUtilInit
// ancestor (for `.w`/`.sp`) and a GoRouter (for `context.canPop()`), so the
// host wires up a minimal version of each.
import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/config/index.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/advertisement/index.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/chat/index.dart';
import 'package:course_fisher/feature/forum/index.dart';
import 'package:course_fisher/feature/home/index.dart';
import 'package:course_fisher/feature/learn/index.dart';
import 'package:course_fisher/feature/learning/index.dart';
import 'package:course_fisher/feature/onboarding/index.dart';
import 'package:course_fisher/feature/profile/index.dart';
import 'package:course_fisher/feature/support/index.dart';
import 'package:course_fisher/feature/wallet/index.dart';
import 'package:course_fisher/feature/wishlist/index.dart';

Map<String, dynamic> _courseJson(int id, String title) => {
  'id': id,
  'slug': 'course-$id',
  'title': title,
  'description': 'A great course.',
  'isFree': false,
  'level': 'beginner',
  'type': 'online',
  'isFeatured': true,
  'price': '1500.00',
  'discountedPrice': '999.00',
  'avgRating': 4.6,
  // Every card renders the recurring class window, so keep it in the shared
  // fixture — it's what makes the cards their tallest, and a rail that's too
  // short for it overflows.
  'startHour': '06:00',
  'endHour': '08:00',
  'teacher': {'id': 't1', 'name': 'Ram Karki'},
  'category': {'id': 4, 'slug': 'mobile', 'title': 'Mobile'},
};

class _FakeHomeService implements HomeService {
  /// Flips Home's three course sections to empty, so a test can assert that a
  /// section with nothing in it hides its header too. Set it inside a test and
  /// reset it with `addTearDown`.
  static bool emptyCourseSections = false;

  /// When set, `fetchShowcase` parses what this returns instead of composing
  /// the legacy three-rail shape — so a test can drive the **real**
  /// `GET /courses/showcase` payload: admin-named rails, `topRated`, and
  /// `interests[]`. Takes the requested `categoryId`, so a test can also make
  /// the response depend on the chip. Reset it with `addTearDown`.
  static Map<String, dynamic>? Function(int? categoryId)? showcaseBuilder;

  /// Every `categoryId` `fetchShowcase` has been asked for, oldest first —
  /// how a test proves a category chip is a server round-trip and not a
  /// decoration.
  static final List<int?> showcaseCategoryIds = <int?>[];

  /// When set, `searchCourses` answers with these raw course payloads — so a
  /// test can check what the search screen *filters out* of a server
  /// response. Reset it with `addTearDown`.
  static List<Map<String, dynamic>>? searchResults;

  /// Mirrors `GET /courses/:id/preview`: HTML rich-text fields, sections with
  /// their lessons embedded, and `myEnrollmentStatus`.
  @override
  Future<Result<CourseModel>> fetchCourseDetail(int id) async {
    final json = _courseJson(id, 'Flutter From Scratch');
    json['sectionsCount'] = 8;
    // The cohort's calendar span. Written without a `Z` on purpose: parsed as
    // local time, the rendered day can't drift with the test machine's zone.
    json['startTime'] = '2026-01-12T06:00:00';
    json['endTime'] = '2026-03-09T08:00:00';
    // A single 3-star review: the histogram's widest possible label ("100%")
    // on one row and "0%" on the other four. This is the shape that used to
    // wrap the percent sign onto a second line.
    json['avgRating'] = 3.0;
    json['ratingsCount'] = 1;
    // Sent by the backend (live course 5 reports 6) and deliberately not drawn.
    json['studentsCount'] = 6;
    json['ratingBreakdown'] = {'5': 0, '4': 0, '3': 100, '2': 0, '1': 0};
    json['description'] = '<p>A great course.</p>';
    // Sent under the snake_case alias on purpose — the app has to read it.
    json['short_description'] = 'Ship real apps, not toy demos.';
    json['whatYouWillLearn'] =
        '<ul><li>Build widgets</li><li>Ship apps</li></ul>';
    json['requirements'] = '<ul><li>A laptop</li></ul>';
    // Course 2 is reserved for exercising the "payment under review" CTA
    // (a manual/QR proof awaiting admin verification).
    // Course 23 is the enrolled student's view — the only state where the
    // Rate CTA and the reviews link sit next to each other.
    // Course 25 finished the course. `completed` still grants access
    // (`docs/student_api.md` §6) — it used to fall through this parser's
    // catch-all to "never enrolled" and offer them an Enroll button the
    // server answers with `409 Already enrolled in this course`.
    // Course 26 is that same dead end reached the other way: a free course
    // whose preview admits to no enrollment at all, where only
    // `GET /enrollments/course/:id` knows the student is already in.
    json['myEnrollmentStatus'] = switch (id) {
      2 => 'pending_verification',
      23 => 'active',
      25 => 'completed',
      _ => null,
    };
    if (id == 26) {
      json['isFree'] = true;
      json['price'] = null;
      json['discountedPrice'] = null;
    }
    // Course 24 is the cohort that has already started: the backend has shut
    // enrollment, so nobody new can buy in.
    if (id == 24) json['enrollmentOpen'] = false;
    // Course 27 is full: 12 seats configured, none left.
    if (id == 27) {
      json['totalSeats'] = 12;
      json['seatsLeft'] = 0;
    }
    // Course 28 is the one the admin pulled from the app.
    if (id == 28) json['isHiddenFromApp'] = true;
    // Course 30 is the live shape of three of the seven real courses: a
    // Rs. 999 course with a two-class free trial, where the trial also ships
    // as a Rs. 0 bundle (see fetchCourseBundles). The price slot must still
    // read the price.
    if (id == 30) json['freeTrial'] = {'available': true, 'classCount': 2};
    // Course 40 is a student on the free trial alone: enrolled, trial used,
    // the paid installment still to buy — the bar's "Pay installment" +
    // "Go to course" layout.
    if (id == 40) {
      json['freeTrial'] = {'available': true, 'classCount': 3, 'used': true};
      json['myEnrollmentStatus'] = 'active';
    }
    // Course 31 is a paid course whose payload carried no readable price —
    // the slot must not fall back to "Free".
    if (id == 31) {
      json['price'] = null;
      json['discountedPrice'] = null;
      json['effectivePrice'] = null;
    }
    // Course 29 is full *and* already owned — the insider whose access a full
    // room must not revoke.
    if (id == 29) {
      json['totalSeats'] = 12;
      json['seatsLeft'] = 0;
      json['myEnrollmentStatus'] = 'active';
    }
    json['sections'] = [
      {
        'id': 3,
        'title': 'Getting started',
        'order': 0,
        'isFree': true,
        'lessons': [
          {
            'id': 89,
            'title': 'HTML & CSS Crash Course',
            'order': 0,
            'type': 'video',
            'isFreePreview': true,
            'videoUrl': 'https://example.com/v.mp4',
            'videoDuration': 320,
          },
          // No `videoUrl` — the server withholds it for lessons this caller
          // can't watch, which is the lock signal the curriculum reads.
          {
            'id': 90,
            'title': 'JavaScript Essentials',
            'order': 1,
            'type': 'video',
            'isFreePreview': false,
            'videoUrl': null,
          },
        ],
      },
      {'id': 4, 'title': 'Widgets 101', 'order': 1, 'isFree': false},
    ];
    return Result.success(CourseModel.fromJson(json));
  }

  @override
  Future<Result<List<CourseModel>>> fetchRelatedCourses(int id) async =>
      Result.success([CourseModel.fromJson(_courseJson(18, 'Related Course'))]);

  /// Mirrors `GET /courses/:id/modules`: a flat, API-ordered list — a promo
  /// "offer" card followed by day content (an unlocked recorded class and a
  /// locked scheduled one). No `bundleId`/`order` in the real feed anymore.
  @override
  Future<Result<List<CourseModuleModel>>> fetchCourseModules(int id) async =>
      Result.success([
        CourseModuleModel.fromJson({
          'id': 28,
          'title': 'Our Teacher will be absent today',
          'description':
              'Hey students, due to a personal reason the teacher '
              "won't be able to attend the class today",
          'type': 'notification',
          'status': 'completed',
          // Arrives locked even for an enrolled student, which is half of why
          // it has no business on the public course page.
          'isUnlocked': false,
        }),
        CourseModuleModel.fromJson({
          'id': 27,
          'title': 'You will get first 2 live classes for free',
          'description': '<p><em>Enjoy </em>first 2 live classes for free</p>',
          'type': 'offer',
          'offerData': {
            'image': 'https://example.com/offer.webp',
            'layout': 'info',
          },
          'status': 'completed',
          'isUnlocked': true,
          'hasResponded': false,
        }),
        // An `ad` card: same `offerData` shape, different dress — and a `cta`
        // layout, so it links out instead of asking for a response.
        CourseModuleModel.fromJson({
          'id': 30,
          'title': 'New: Data Science Bootcamp',
          'description': 'Enrollment closes Friday.',
          'type': 'ad',
          'offerData': {
            'layout': 'cta',
            'ctaUrl': 'https://linkingdreams.com/courses/data-science',
          },
          'status': 'draft',
          'isUnlocked': true,
        }),
        CourseModuleModel.fromJson({
          'id': 14,
          'courseId': id,
          'title': 'HTML5 & Semantic Markup',
          'status': 'completed',
          'recordedClassUrl': 'https://www.youtube.com/watch?v=pQN-pnXPaVg',
          'isUnlocked': true,
        }),
        CourseModuleModel.fromJson({
          'id': 21,
          'courseId': id,
          'title': 'MongoDB & NoSQL Data Modeling',
          'status': 'scheduled',
          'joinClassUrl': 'https://meet.google.com/abc-defg-hij',
          'startTime': '2026-07-27T15:57:58.303Z',
          'isUnlocked': false,
        }),
      ]);

  @override
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  }) async {
    final modulesResult = await fetchCourseModules(courseId);
    final list = modulesResult.dataOrNull ?? [];
    final match = list.firstWhere(
      (m) => m.id == moduleId,
      orElse: () => CourseModuleModel(
        id: moduleId,
        courseId: courseId,
        title: 'Mock Module',
        status: ModuleStatus.scheduled,
      ),
    );
    return Result.success(match);
  }

  /// Records offer responses so the test can assert the POST fired, and with
  /// which choice.
  final List<({int courseId, int moduleId, String? choiceId})> offerResponses =
      [];

  @override
  Future<Result<ModuleOfferResponse>> respondToOffer({
    required int courseId,
    required int moduleId,
    String? choiceId,
  }) async {
    offerResponses.add((
      courseId: courseId,
      moduleId: moduleId,
      choiceId: choiceId,
    ));
    return Result.success(
      ModuleOfferResponse.fromJson({
        'id': 4,
        'moduleId': moduleId,
        'courseId': courseId,
        'studentId': 'jR4JL9s0r6pOC601ZEauQnsuTD85anJd',
        'choiceId': null,
        'createdAt': '2026-08-11T07:21:31.917Z',
      }),
    );
  }

  @override
  Future<Result<List<BannerModel>>> fetchBanners() async =>
      const Result.success([]);

  @override
  Future<Result<List<CategoryModel>>> fetchCategories() async =>
      const Result.success([
        CategoryModel(id: 1, slug: 'development', title: 'Development'),
        CategoryModel(id: 2, slug: 'business', title: 'Business'),
      ]);

  @override
  /// Home's three course sections were all empty here, so nothing in the
  /// suite ever laid out a rail — which is how a rail that ended 108 logical
  /// pixels below its own cards shipped unnoticed. Each section now returns
  /// courses shaped like the live catalogue: no `avgRating`, so the rating row
  /// collapses and the cards are well short of the worst case a fixed rail
  /// height has to assume.
  Future<Result<List<CourseModel>>> fetchFeatured() async => Result.success(
    emptyCourseSections
        ? const []
        : [
            CourseModel.fromJson(
              _courseJson(7, 'Featured: Data Science')..['isFeatured'] = true,
            ),
          ],
  );

  @override
  /// The **verbatim shape** of the live `GET /instructors/:id`: headline, bio,
  /// stats and courses, and no `id`, `name` or `image` whatsoever. The photo
  /// and the name exist only on the course payload that linked here, which is
  /// why this response has to be merged onto the seed rather than replace it.
  Future<Result<InstructorModel>> fetchInstructor(String id) async =>
      Result.success(
        InstructorModel.fromJson({
          'headline': 'I build devs, not just apps.',
          'bio': 'Full-stack developer, educator and content creator.',
          'studentsCount': 77166,
          'reviewsCount': 10578,
          'coursesCount': 2,
          'courses': [
            _courseJson(5, 'Docker Deep Dive'),
            _courseJson(6, 'Node.js Course'),
          ],
        }),
      );

  @override
  Future<Result<List<CourseModel>>> fetchRecommended() async => Result.success(
    emptyCourseSections
        ? const []
        : [
            // A two-line title and a one-line title, so a rail has cards of
            // differing heights to align.
            CourseModel.fromJson(
              _courseJson(
                11,
                'Entrance Preparation Class For Finland  - English',
              )..['avgRating'] = null,
            ),
            CourseModel.fromJson(
              _courseJson(12, 'Node Basics')..['avgRating'] = null,
            ),
          ],
  );

  @override
  Future<Result<ShowcaseModel>> fetchShowcase({int? categoryId}) async {
    showcaseCategoryIds.add(categoryId);
    final payload = showcaseBuilder?.call(categoryId);
    if (payload != null) return Result.success(ShowcaseModel.fromJson(payload));
    return Result.success(
      ShowcaseModel.legacy(
        recommended: (await fetchRecommended()).dataOrNull ?? const [],
        popular: (await fetchPopular()).dataOrNull ?? const [],
        featured: (await fetchFeatured()).dataOrNull ?? const [],
      ),
    );
  }

  @override
  Future<Result<List<CourseModel>>> fetchPopular() async => Result.success(
    emptyCourseSections
        ? const []
        : [
            CourseModel.fromJson(
              _courseJson(13, 'Popular: Flutter Widgets')..['avgRating'] = null,
            ),
            CourseModel.fromJson(
              _courseJson(14, 'Popular: Dart Streams')..['avgRating'] = null,
            ),
          ],
  );

  @override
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
  }) async => Result.success(
    (searchResults ?? const []).map(CourseModel.fromJson).toList(),
  );

  /// Course 3 stands in for a *priced* course that still has a free way in —
  /// a Rs. 0 first installment alongside paid ones. Every other course keeps an
  /// empty bundle list so the plain "Enroll now" cases are unaffected.
  @override
  Future<Result<List<CourseBundleModel>>> fetchCourseBundles(int id) async {
    // Course 30 carries the same Rs. 0 trial bundle as course 3 — the pair is
    // what makes `hasFreeOption` true on a priced course, and course 30 adds
    // `freeTrial.available` on top of it.
    if (id == 40) {
      return Result.success([
        CourseBundleModel.fromJson({
          'id': 41,
          'courseId': id,
          'title': 'FREE',
          'price': '0',
          'order': 0,
          'moduleIds': [1, 2, 3],
          'access': 'bundle',
          'isUnlocked': true,
        }),
        CourseBundleModel.fromJson({
          'id': 42,
          'courseId': id,
          'title': 'Full',
          'price': '5000',
          'order': 1,
          'moduleIds': [4, 5],
          'canPurchase': true,
        }),
      ]);
    }
    if (id != 3 && id != 30) return const Result.success([]);
    return Result.success([
      CourseBundleModel.fromJson({
        'id': 31,
        'courseId': id,
        'title': 'FREE',
        'price': '0',
        'order': 0,
        'moduleIds': [1, 2, 3],
      }),
      CourseBundleModel.fromJson({
        'id': 32,
        'courseId': id,
        'title': 'CORE',
        'price': '200',
        'order': 1,
        'moduleIds': [4, 5],
      }),
    ]);
  }
}

class _FakeLearningService implements LearningService {
  @override
  Future<Result<List<CertificateModel>>> fetchCertificates() async =>
      Result.success([
        CertificateModel.fromJson({
          'id': 1,
          'courseId': 19,
          'courseTitle': 'Full-Stack Web Development Bootcamp — 2026 cohort',
          'uid': 'CF-2026-0001',
          'url': 'https://cdn.example.com/certs/1.pdf',
          'issuedAt': '2026-09-01T10:00:00.000Z',
        }),
      ]);

  /// Mirrors the current `GET /enrollments/history`: `progress` is an object of
  /// module counts, and the embedded course is a trimmed summary.
  @override
  Future<Result<List<EnrollmentModel>>> fetchMyLearning({
    int page = 1,
    int limit = 20,
  }) async => Result.success([
    EnrollmentModel.fromJson({
      'id': 1,
      'status': 'active',
      'accessType': 'full',
      'pricePaid': '249.99',
      'enrolledAt': '2026-08-02T14:24:55.527Z',
      'completedAt': null,
      'courseId': 1,
      'course': _courseJson(1, 'Flutter From Scratch'),
      'progress': {
        'totalModules': 11,
        'completedModules': 5,
        'progressPercent': 45,
        'unlockedModules': 11,
        'hasLockedModules': false,
      },
    }),
    EnrollmentModel.fromJson({
      'id': 2,
      'status': 'completed',
      'accessType': 'free',
      'courseId': 2,
      'course': _courseJson(2, 'Advanced Dart'),
      'progress': {
        'totalModules': 8,
        'completedModules': 8,
        'progressPercent': 100,
        'unlockedModules': 8,
        'hasLockedModules': false,
      },
    }),
  ]);

  /// The course page's second opinion on ownership. Null by default — the
  /// real endpoint's "not enrolled" `404` — so every other course-detail test
  /// keeps reading purchase state off the preview alone, exactly as before.
  /// [courseEnrollment] is how the one test that cares opts in.
  EnrollmentModel? courseEnrollment;

  @override
  Future<Result<EnrollmentModel?>> fetchCourseEnrollment(int courseId) async =>
      Result.success(courseEnrollment);
}

/// Mirrors `GET /advertisements`. Ad 1 is the real live one (banner/top/home);
/// the rest exercise the placements and the course targeting the single live
/// ad can't.
class _FakeAdvertisementService implements AdvertisementService {
  _FakeAdvertisementService({this.noAds = false});

  /// Serves an empty inventory — the case where every self-hiding promo slot
  /// on a screen collapses at once, which is what exposes a gap left behind by
  /// one of them.
  final bool noAds;

  int fetchCount = 0;

  static Map<String, dynamic> _json(
    int id,
    String title, {
    String screen = 'home',
    String placement = 'top',
    int? courseId,
    String? linkUrl = 'https://www.knowlary.com/',
  }) => {
    'id': id,
    'title': title,
    'type': 'banner',
    'placement': placement,
    'screen': screen,
    'courseId': courseId,
    'imageUrl': 'https://cdn.coursefisher.com/ads/$id.png',
    'linkUrl': linkUrl,
    'metadata': null,
  };

  /// `screen` tokens requested, in order — so a test can prove course detail
  /// really puts the filter on the wire rather than re-reading Home's cache.
  final List<String> screenRequests = [];

  @override
  Future<Result<AdvertisementPage>> fetchAdvertisements({
    int page = 1,
    int limit = 100,
    String? screen,
  }) async {
    if (screen != null) screenRequests.add(screen);
    fetchCount++;
    if (noAds || page > 1) return const Result.success(AdvertisementPage.empty);
    final rows = [..._inventory, if (screen != null) ..._lateAds];
    return Result.success(
      AdvertisementPage.fromJson({
        // Exactly what the server does with `?screen=`: a **literal** match.
        // Emulated rather than ignored, because the point of that query is
        // that its token is a guess — most of this inventory is spelled
        // `course_detail`, so `?screen=course-detail` returns almost none of
        // it. A client that trusted the filtered response would render a
        // nearly empty course page.
        'data': screen == null
            ? rows
            : [
                for (final row in rows)
                  if (row['screen'] == screen) row,
              ],
        'page': 1,
        'limit': 100,
        'hasMore': false,
      }),
    );
  }

  /// A row only the targeted query returns — an ad published after the shared
  /// inventory was cached, and the one spelled the way the query asks.
  static final List<Map<String, dynamic>> _lateAds = [
    // Course 11 is used by nothing else, so this ad owns its slot outright
    // whatever the page's own promo cards do to the slot cap.
    _json(
      9,
      'Fresh course eleven promo',
      screen: 'course-detail',
      placement: 'inline',
      courseId: 11,
    ),
  ];

  static final List<Map<String, dynamic>> _inventory = [
    _json(1, 'Graphic Design with ai'),
    _json(2, 'Bottom of home', placement: 'bottom'),
    // Global: shows on every course page.
    _json(3, 'Every course promo', screen: 'course_detail'),
    // Pinned to course 1 only.
    _json(4, 'Course one only', screen: 'course_detail', courseId: 1),
    // Pinned elsewhere — must never appear on course 1.
    _json(5, 'Course nine only', screen: 'course_detail', courseId: 9),
    // One per placement, all pinned to course 5 so they own their slots
    // outright — ads 3 and 4 above are both `top` on course 1, and with
    // a slot capped at one they would win it.
    _json(
      6,
      'Course top ad',
      screen: 'course_detail',
      placement: 'top',
      courseId: 5,
    ),
    _json(
      7,
      'Course inline ad',
      screen: 'course_detail',
      placement: 'inline',
      courseId: 5,
    ),
    _json(
      8,
      'Course bottom ad',
      screen: 'course_detail',
      placement: 'bottom',
      courseId: 5,
    ),
  ];

  @override
  Future<Result<AdvertisementModel>> fetchAdvertisement(int id) async =>
      Result.success(AdvertisementModel.fromJson(_json(id, 'Ad $id')));
}

class _FakeWishlistService implements WishlistService {
  /// Counts fetches so a test can prove a pull actually refetched.
  int fetchCount = 0;

  @override
  Future<Result<List<WishlistItemModel>>> fetchWishlist({
    int page = 1,
    int limit = 20,
  }) async {
    fetchCount++;
    return Result.success([
      WishlistItemModel.fromJson({'id': 10, 'course': _courseJson(3, 'UI/UX')}),
      WishlistItemModel.fromJson({
        'id': 11,
        'course': _courseJson(4, 'Firebase'),
      }),
    ]);
  }

  @override
  Future<Result<WishlistItemModel>> addToWishlist(int courseId) async =>
      Result.success(
        WishlistItemModel.fromJson({
          'id': 99,
          'course': _courseJson(courseId, 'Added'),
        }),
      );

  @override
  Future<Result<void>> removeFromWishlist(int wishlistId) async =>
      const Result.success(null);
}

/// AuthCubit now reconciles every sign-in through `get-session`, so a test that
/// signs a user in would otherwise fire a real request and leave the
/// connectivity check's timer pending. Only the session-resolving members are
/// exercised here; the rest throw so an unexpected call fails loudly instead of
/// silently returning a canned success.
class _FakeAuthService implements AuthService {
  static const user = AuthUser(
    id: 'u1',
    email: 'asha@example.com',
    name: 'Asha Sharma',
  );

  @override
  Future<Result<AuthUser>> currentUser() async => const Result.success(user);

  // A signed-in fake needs a stored token: `AuthCubit` treats the token as the
  // precondition for `get-session` and resolves to signed-out without one,
  // exactly as it does on a device.
  @override
  Future<String?> readToken() async => 'test-session-token';

  @override
  Future<Result<void>> signOut() async => const Result.success(null);

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeProfileService implements ProfileService {
  @override
  Future<Result<StudentModel>> fetchProfile() async => Result.success(
    StudentModel.fromJson({
      'id': 'usr_1',
      'name': 'Asha Sharma',
      'email': 'asha@example.com',
      'accountType': 'student',
      'phoneNumber': '+9779800000000',
      'bio': 'Learning Flutter',
    }),
  );

  @override
  Future<Result<StudentModel>> updateProfile({
    String? name,
    String? phoneNumber,
    String? whatsappNumber,
    String? bio,
    String? academic,
    String? occupation,
    DateTime? dateOfBirth,
    String? currentAddress,
    String? homeAddress,
  }) async => Result.success(
    StudentModel.fromJson({
      'id': 'usr_1',
      'name': name ?? 'Asha Sharma',
      'email': 'asha@example.com',
      'accountType': 'student',
      'phoneNumber': phoneNumber,
      'whatsappNumber': whatsappNumber,
      'bio': bio,
      'academic': academic,
      'occupation': occupation,
      'dateOfBirth': dateOfBirth?.toIso8601String(),
      'currentAddress': currentAddress,
      'homeAddress': homeAddress,
    }),
  );

  @override
  Future<Result<ProfileOptions>> fetchOptions() async => Result.success(
    ProfileOptions.fromJson({
      'academicBackgrounds': [
        {'value': 'see', 'label': 'SEE / Class 10'},
      ],
      'occupations': [
        {'value': 'student', 'label': 'Student'},
      ],
    }),
  );

  @override
  Future<Result<void>> skipPreferences() async => const Result.success(null);

  @override
  Future<Result<StudentModel>> uploadAvatar(File file) async =>
      const Result.failure(Failure.unknown('not in this fake'));

  @override
  Future<Result<List<int>>> fetchPreferences() async => Result.success([4]);

  @override
  Future<Result<List<int>>> updatePreferences(List<int> categoryIds) async =>
      Result.success(categoryIds);
}

/// Mirrors the learn endpoints. Module 16 is unlocked but *scheduled with no
/// recording* — so the player shows its placeholder (no platform WebView) while
/// still loading the module's notes/assignments for the sub-tabs.
/// Stands in for the wallet API. Course detail loads the course's order on
/// every open, so without this the screen awaits a real network call and never
/// reaches its success state under test.
class _FakePaymentService implements PaymentService {
  @override
  Future<Result<Uint8List>> downloadInvoice(int id) async =>
      const Result.failure(Failure.unknown('not in this fake'));

  /// Orders keyed by course id — empty by default, so a course simply has no
  /// order. Populate it to exercise the payment-proof card.
  final Map<int, PaymentTransactionModel> transactionsByCourse = {};

  /// Every `GET /transactions?courseId=` — one entry per call, so a test can
  /// prove the screen asks once rather than pulling the whole wallet.
  final List<int> courseLookups = [];

  @override
  Future<Result<PaymentTransactionModel>> fetchTransactionForCourse(
    int courseId,
  ) async {
    courseLookups.add(courseId);
    final match = transactionsByCourse[courseId];
    return match == null
        ? const Result.failure(
            Failure.notFound('No transaction found for this course.'),
          )
        : Result.success(match);
  }

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchMyTransactions({
    String? status,
  }) async => Result.success(transactionsByCourse.values.toList());

  @override
  Future<Result<List<PaymentTransactionModel>>> fetchPendingTransactions() =>
      fetchMyTransactions(status: 'pending');

  @override
  Future<Result<PaymentTransactionModel>> fetchTransaction(int id) async {
    for (final t in transactionsByCourse.values) {
      if (t.id == id) return Result.success(t);
    }
    return const Result.failure(Failure.notFound('Payment not found.'));
  }

  @override
  Future<Result<EnrollmentIntentResult>> createEnrollmentIntent({
    required int courseId,
    String mode = 'full',
    List<int>? sectionIds,
    List<int>? bundleIds,
    String? couponCode,
    String provider = 'esewa_sdk',
  }) async => Result.success(
    EnrollmentIntentResult.fromJson(const {'status': 'pending'}),
  );

  @override
  Future<Result<EsewaSdkPayment>> initiatePayment({
    required int transactionId,
    String provider = 'esewa_sdk',
  }) async =>
      const Result.failure(Failure.unknown('No gateway in the test harness.'));

  @override
  Future<Result<PaymentStatusModel>> fetchPaymentStatus({
    required String providerRef,
    String provider = 'esewa_sdk',
  }) async =>
      const Result.failure(Failure.unknown('No gateway in the test harness.'));
}

/// Stands in for `/refunds`. Empty by default — an order simply has no refund
/// request — so the payment screen shows the request card. Populate
/// [refundsByTransaction] to exercise the status card instead.
class _FakeRefundService implements RefundService {
  final Map<int, RefundModel> refundsByTransaction = {};

  /// Every `POST /refunds` body, so a test can prove what was actually filed.
  final List<({int transactionId, String reason})> requests = [];

  @override
  Future<Result<RefundModel>> requestRefund({
    required int transactionId,
    required String reason,
  }) async {
    requests.add((transactionId: transactionId, reason: reason));
    final refund = RefundModel.fromJson({
      'id': 900 + transactionId,
      'status': 'pending',
      'transactionId': transactionId,
      'reason': reason,
      'createdAt': DateTime.now().toIso8601String(),
    });
    refundsByTransaction[transactionId] = refund;
    return Result.success(refund);
  }

  @override
  Future<Result<List<RefundModel>>> fetchMyRefunds({
    String? status,
    int limit = 100,
  }) async => Result.success(refundsByTransaction.values.toList());

  @override
  Future<Result<RefundModel>> fetchRefund(int id) async {
    for (final r in refundsByTransaction.values) {
      if (r.id == id) return Result.success(r);
    }
    return const Result.failure(Failure.notFound('Refund not found.'));
  }

  @override
  Future<Result<RefundModel?>> fetchRefundForTransaction(
    int transactionId,
  ) async => Result.success(refundsByTransaction[transactionId]);
}

/// An ISO timestamp [hours] from now, held inside today when that would cross
/// midnight: these fixtures stand for "today's class", and a suite run late in
/// the evening must not push them into tomorrow.
String _inHours(int hours) {
  final now = DateTime.now();
  final lastMoment = DateTime(now.year, now.month, now.day, 23, 59, 59);
  final at = now.add(Duration(hours: hours));
  return (at.isAfter(lastMoment) ? lastMoment : at).toUtc().toIso8601String();
}

class _FakeLearnService implements LearnService {
  final List<({int courseId, int moduleId, String? choiceId})> offerResponses =
      [];

  /// Every module whose sub-tab content was fetched. The learn screen requests
  /// notes/resources/assignments/announcements/progress as one fan-out, so any
  /// id landing here means that module went to the network.
  final List<int> contentFetches = [];

  /// Every `GET /courses/:id/modules/:moduleId` — one entry per call, so a
  /// repeat shows up as a duplicate.
  final List<int> detailFetches = [];

  @override
  Future<Result<ModuleOfferResponse>> respondToOffer({
    required int courseId,
    required int moduleId,
    String? choiceId,
  }) async {
    offerResponses.add((
      courseId: courseId,
      moduleId: moduleId,
      choiceId: choiceId,
    ));
    return Result.success(
      ModuleOfferResponse.fromJson({
        'id': 4,
        'moduleId': moduleId,
        'courseId': courseId,
        'choiceId': choiceId,
        'createdAt': '2026-08-11T07:21:31.917Z',
      }),
    );
  }

  /// Course 20 mirrors the real `GET /courses/:id/modules/:id` shape for a
  /// finished class: `joinClassUrl` survives the class ending and
  /// `recordedClassUrl` comes back as `""` rather than null. Day 2 has neither.
  /// Course 21 mirrors the live `/courses/:id/modules` payload, where every
  /// day carries `liveStartedAt` and keeps `status: completed` once it has
  /// run. Each test sets the dates it needs.
  static List<Map<String, dynamic>> datedModules = const [];

  @override
  Future<Result<List<CourseModuleModel>>> fetchModules(int courseId) async {
    // Course 22: enrolled, but the instructor hasn't published a single class
    // yet. Nothing to select, so nothing to fetch content for.
    if (courseId == 22) return const Result.success([]);
    // Course 24: a notice riding in the feed alongside one class. The notice
    // is a row of its own in the day strip, never drawn inside the class.
    // (Its id is kept clear of `_moduleDetails`, whose 28 is a payment card.)
    if (courseId == 24) {
      return Result.success([
        CourseModuleModel.fromJson({
          'id': 928,
          'title': 'Our Teacher will be absent today',
          'description':
              'Hey students, due to a personal reason the teacher '
              "won't be able to attend the class today",
          'type': 'notification',
          'status': 'completed',
          'isUnlocked': true,
        }),
        CourseModuleModel.fromJson({
          'id': 29,
          'courseId': courseId,
          'title': 'Class Test - Present & Past Tense',
          'status': 'scheduled',
          'isUnlocked': true,
        }),
      ]);
    }
    if (courseId == 21) {
      return Result.success(
        datedModules.map(CourseModuleModel.fromJson).toList(),
      );
    }
    if (courseId == 20) {
      return Result.success([
        CourseModuleModel.fromJson({
          'id': 41,
          'courseId': courseId,
          'title': 'Wrapped-up class that kept its meet link',
          'status': 'completed',
          'joinClassUrl': 'https://meet.google.com/abc-defg-hij',
          'recordedClassUrl': '',
          'isUnlocked': true,
        }),
        CourseModuleModel.fromJson({
          'id': 42,
          'courseId': courseId,
          'title': 'Class with nothing published yet',
          'status': 'scheduled',
          'recordedClassUrl': '',
          'isUnlocked': true,
        }),
      ]);
    }
    return Result.success([
      // Slot cards ride in the same feed — they must not become Day tabs.
      // The offer is trimmed to its title here; its artwork, layout and
      // choices arrive from `/courses/:id/modules/:moduleId`.
      CourseModuleModel.fromJson({
        'id': 27,
        'title': 'You will get first 2 live classes for free',
        'type': 'offer',
        'status': 'completed',
        'isUnlocked': true,
        'hasResponded': false,
      }),
      // Trimmed exactly like the real list payload: no link, no schedule —
      // those only come back from `/courses/:id/modules/:moduleId`.
      CourseModuleModel.fromJson({
        'id': 16,
        'courseId': courseId,
        'bundleId': 3,
        'title': 'JavaScript Fundamentals & the DOM',
        'description': 'Variables, functions, control flow.',
        'order': 2,
        'status': 'scheduled',
        'isUnlocked': true,
      }),
      CourseModuleModel.fromJson({
        'id': 17,
        'courseId': courseId,
        'bundleId': 4,
        'title': 'React.js: Components, Hooks & State',
        'order': 7,
        'status': 'scheduled',
        'isUnlocked': false,
      }),
      // A paywall card closing the feed: the way past this point costs money.
      // Ordered last — the cubit sorts on `order` whenever the feed carries
      // it, so a card with none would otherwise be shuffled to the front.
      CourseModuleModel.fromJson({
        'id': 28,
        'order': 9,
        'title': 'Unlock the advanced track',
        'description': 'Continue past this point for Rs. 5,500.',
        'type': 'payment',
        'offerData': {
          'layout': 'cta',
          'ctaUrl': 'https://linkingdreams.com/courses/19/checkout',
        },
        'status': 'draft',
        'isUnlocked': true,
      }),
    ]);
  }

  /// Mirrors the real detail payload: each day carries its **own** join link
  /// and window, and — like the live API — none of them state `isUnlocked`.
  static final _moduleDetails = <int, Map<String, dynamic>>{
    16: {
      'id': 16,
      'title': 'JavaScript Fundamentals & the DOM',
      'status': 'scheduled',
      'joinClassUrl': 'https://meet.google.com/day-one-link',
      // Both of today's classes are dated relative to the run: "today" is read
      // off the timestamp now, so a hardcoded date would stop being today the
      // day after it was written.
      'startTime': _inHours(1),
      'endTime': _inHours(2),
    },
    17: {
      'id': 17,
      'title': 'React.js: Components, Hooks & State',
      'status': 'scheduled',
      'joinClassUrl': 'https://meet.google.com/day-two-link',
      'startTime': _inHours(3),
      'endTime': _inHours(4),
    },
    27: {
      'id': 27,
      'title': 'You will get first 2 live classes for free',
      'type': 'offer',
      'description': 'Sit in on the first two sessions, on us.',
      'offerData': {
        'layout': 'choices',
        'choices': [
          {
            'id': '2b31a91a-859c-4d48-b1da-200bd06df8f0',
            'label': 'Count me in',
          },
          {
            'id': 'bc7c802c-1416-4967-a6c3-e3726eeadda3',
            'label': 'Maybe later',
          },
        ],
      },
      'liveEndedAt': '2026-07-27T17:03:35.728Z',
      'status': 'completed',
      'hasResponded': false,
    },
    28: {
      'id': 28,
      'title': 'Unlock the advanced track',
      'description': 'Continue past this point for Rs. 5,500.',
      'type': 'payment',
      'offerData': {
        'layout': 'cta',
        'ctaUrl': 'https://linkingdreams.com/courses/19/checkout',
      },
      'status': 'draft',
    },
  };

  @override
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  }) async {
    detailFetches.add(moduleId);
    final detail = _moduleDetails[moduleId];
    if (detail != null) {
      return Result.success(CourseModuleModel.fromJson(detail));
    }
    // Course 20's classes are defined inline on the list, so echo those back.
    final list = (await fetchModules(courseId)).dataOrNull ?? [];
    final match = list.firstWhere(
      (m) => m.id == moduleId,
      orElse: () => CourseModuleModel(
        id: moduleId,
        courseId: courseId,
        title: 'Mock Module',
        status: ModuleStatus.scheduled,
      ),
    );
    return Result.success(match);
  }

  /// Mirrors the real `/courses/:id/modules/bundles` shape, ownership half
  /// included: the student bought Foundations (which covers day 16), so the
  /// only thing left to sell is the bundle over the locked day 17.
  @override
  Future<Result<List<CourseBundleModel>>> fetchCourseBundles(
    int courseId,
  ) async => Result.success([
    CourseBundleModel.fromJson({
      'id': 3,
      'courseId': courseId,
      'title': 'Foundations',
      'price': '4500.00',
      'order': 0,
      'moduleIds': [16],
      'access': 'bundle',
      'isUnlocked': true,
      'ownedModuleIds': [16],
      'pricePaid': '4500.00',
      'purchasedAt': '2026-06-02T10:31:00.000Z',
    }),
    CourseBundleModel.fromJson({
      'id': 4,
      'courseId': courseId,
      'title': 'Deep Dive',
      'price': '5500.00',
      'order': 1,
      'moduleIds': [17],
      'isUnlocked': false,
      'ownedModuleIds': <int>[],
    }),
  ]);

  @override
  Future<Result<List<CourseSectionSummary>>> fetchCurriculum(
    int courseId,
  ) async => Result.success([
    CourseSectionSummary.fromJson({
      'id': 47,
      'title': 'Frontend Foundations',
      'order': 1,
      'isUnlocked': true,
      'lessons': [
        {'id': 89, 'title': 'HTML & CSS Crash Course', 'videoUrl': null},
      ],
    }),
  ]);

  @override
  Future<Result<CourseProgressModel>> fetchCourseProgress(int courseId) async =>
      Result.success(
        CourseProgressModel.fromJson({
          'courseId': courseId,
          'totalModules': 10,
          'completedModules': 3,
          'progressPercent': 30,
        }),
      );

  @override
  Future<Result<List<ModuleNoteModel>>> fetchModuleNotes(int moduleId) async {
    contentFetches.add(moduleId);
    return Result.success([
      ModuleNoteModel.fromJson({
        'id': 8,
        'moduleId': moduleId,
        'title': 'Debugging with the console',
        'content': '<p>Use <code>console.table</code>.</p>',
        'files': [],
      }),
    ]);
  }

  @override
  Future<Result<List<ModuleResourceModel>>> fetchModuleResources(
    int moduleId,
  ) async => Result.success([
    ModuleResourceModel.fromJson({
      'id': 7,
      'type': 'link',
      'title': 'MDN: JavaScript Guide',
      'url': 'https://developer.mozilla.org/',
    }),
  ]);

  @override
  Future<Result<List<ModuleAssignmentModel>>> fetchModuleAssignments(
    int moduleId,
  ) async => Result.success([
    ModuleAssignmentModel.fromJson({
      'id': 4,
      'moduleId': moduleId,
      'title': 'Build an Interactive To-Do List',
      'description': 'Vanilla JS.',
      'dueAt': '2026-06-25T15:57:48.942Z',
      'maxScore': 100,
    }),
  ]);

  @override
  Future<Result<List<ModuleAnnouncementModel>>> fetchModuleAnnouncements(
    int moduleId,
  ) async {
    contentFetches.add(moduleId);
    return Result.success([
      ModuleAnnouncementModel.fromJson({
        'id': 3,
        'title': 'Recording + starter repo posted',
        'content': 'Clone it first.',
        'publishedAt': '2026-07-23T15:57:49.449Z',
      }),
    ]);
  }

  @override
  Future<Result<ModuleProgressModel>> fetchModuleProgress(int moduleId) async =>
      Result.success(
        ModuleProgressModel.fromJson({
          'moduleId': moduleId,
          'isCompleted': false,
        }),
      );

  @override
  Future<Result<List<AssignmentSubmissionModel>>> fetchMyAssignmentSubmissions(
    int courseId,
  ) async => const Result.success([]);

  @override
  Future<Result<AssignmentSubmissionModel>> submitAssignment(
    int assignmentId, {
    String notes = '',
    List<String> links = const [],
    List<File> files = const [],
  }) async => Result.success(
    AssignmentSubmissionModel.fromJson({
      'id': 2,
      'assignmentId': assignmentId,
      'status': 'submitted',
      'text': notes,
      'links': links,
      'submittedAt': '2026-07-25T15:58:28.828Z',
    }),
  );
}

/// Mirrors the course-chat endpoints. Message 2 is authored by user `u1` (the
/// signed-in fake), so it renders as "mine"; message 1 is from an instructor.
class _FakeChatService implements ChatService {
  final List<Map<String, dynamic>> _messages = [
    {
      'id': 1,
      'body': 'Welcome everyone to the course!',
      'sender': {'id': 'ins_1', 'name': 'Piyush Garg', 'role': 'instructor'},
      'createdAt': '2026-07-27T09:00:00.000Z',
    },
    {
      'id': 2,
      'body': 'Thanks, excited to get started!',
      'sender': {'id': 'u1', 'name': 'Asha Sharma'},
      'createdAt': '2026-07-27T09:05:00.000Z',
    },
  ];

  @override
  Future<Result<List<ChatMessageModel>>> fetchMessages(
    int courseId, {
    int page = 1,
    int limit = 30,
  }) async => Result.success(
    page == 1
        ? _messages.map(ChatMessageModel.fromJson).toList()
        : const <ChatMessageModel>[],
  );

  @override
  Future<Result<ChatMessageModel>> sendMessage(
    int courseId, {
    required String body,
    int? parentId,
  }) async {
    final json = {
      'id': _messages.length + 1,
      'body': body,
      'parentId': parentId,
      'sender': {'id': 'u1', 'name': 'Asha Sharma'},
      'createdAt': '2026-07-27T09:10:00.000Z',
    };
    _messages.add(json);
    return Result.success(ChatMessageModel.fromJson(json));
  }

  @override
  Future<Result<ChatMessageModel>> updateMessage(
    int courseId,
    int messageId, {
    required String body,
  }) async => Result.success(
    ChatMessageModel.fromJson({
      'id': messageId,
      'body': body,
      'isEdited': true,
      'sender': {'id': 'u1', 'name': 'Asha Sharma'},
    }),
  );

  @override
  Future<Result<bool>> deleteMessage(int courseId, int messageId) async =>
      const Result.success(true);

  @override
  Future<Result<bool>> markRead(int courseId, int lastReadMessageId) async =>
      const Result.success(true);

  @override
  Future<Result<int>> unreadCount(int courseId) async =>
      const Result.success(0);

  @override
  Future<Result<List<ChatMemberModel>>> fetchMembers(
    int courseId, {
    int page = 1,
    int limit = 50,
  }) async => Result.success([
    ChatMemberModel.fromJson({'id': 'u1', 'name': 'Asha Sharma'}),
    ChatMemberModel.fromJson({
      'id': 'ins_1',
      'name': 'Piyush Garg',
      'role': 'instructor',
    }),
  ]);
}

/// Mirrors the course-forum endpoints. Two threads (an answered question by the
/// signed-in user `u1`, and an instructor discussion); the thread detail embeds
/// an accepted answer and a nested reply.
class _FakeForumService implements ForumService {
  final List<ForumThreadModel> _threads = [
    ForumThreadModel.fromJson({
      'id': 1,
      'type': 'question',
      'title': 'How do I deploy a Flutter app?',
      'body': 'I finished the build section — what are the release steps?',
      'author': {'id': 'u1', 'name': 'Asha Sharma'},
      'voteCount': 3,
      'replyCount': 2,
      'isAnswered': true,
      'createdAt': '2026-07-27T08:00:00.000Z',
    }),
    ForumThreadModel.fromJson({
      'id': 2,
      'type': 'discussion',
      'title': 'Best state management for beginners?',
      'body': 'Cubit vs Riverpod — what did you settle on?',
      'author': {'id': 'ins_1', 'name': 'Piyush Garg', 'role': 'instructor'},
      'voteCount': 5,
      'replyCount': 0,
      'createdAt': '2026-07-27T07:00:00.000Z',
    }),
  ];

  @override
  Future<Result<List<ForumThreadModel>>> fetchThreads(
    int courseId, {
    int page = 1,
    int limit = 15,
    ForumThreadType? type,
    ForumSort sort = ForumSort.latest,
    String? search,
  }) async => Result.success(page == 1 ? _threads : const []);

  @override
  Future<Result<ForumThreadModel>> fetchThread(int threadId) async =>
      Result.success(
        ForumThreadModel.fromJson({
          'id': threadId,
          'type': 'question',
          'title': 'How do I deploy a Flutter app?',
          'body': 'I finished the build section — what are the release steps?',
          'author': {'id': 'u1', 'name': 'Asha Sharma'},
          'voteCount': 3,
          'isAnswered': true,
          'createdAt': '2026-07-27T08:00:00.000Z',
          'posts': [
            {
              'id': 10,
              'body': 'Run flutter build apk --release, then sign it.',
              'author': {
                'id': 'ins_1',
                'name': 'Piyush Garg',
                'role': 'instructor',
              },
              'isAnswer': true,
              'voteCount': 4,
              'createdAt': '2026-07-27T08:10:00.000Z',
            },
            {
              'id': 11,
              'body': 'That worked, thank you!',
              'parentId': 10,
              'author': {'id': 'u1', 'name': 'Asha Sharma'},
              'createdAt': '2026-07-27T08:20:00.000Z',
            },
          ],
        }),
      );

  @override
  Future<Result<ForumThreadModel>> createThread(
    int courseId, {
    required ForumThreadType type,
    required String title,
    required String body,
    int? sectionId,
    int? lessonId,
  }) async => Result.success(
    ForumThreadModel.fromJson({
      'id': 99,
      'type': type.apiValue,
      'title': title,
      'body': body,
      'author': {'id': 'u1', 'name': 'Asha Sharma'},
      'createdAt': '2026-07-27T09:00:00.000Z',
    }),
  );

  @override
  Future<Result<ForumThreadModel>> updateThread(
    int threadId, {
    String? title,
    String? body,
    ForumThreadType? type,
  }) async => fetchThread(threadId);

  @override
  Future<Result<bool>> deleteThread(int threadId) async =>
      const Result.success(true);

  @override
  Future<Result<bool>> voteThread(int threadId, {required bool up}) async =>
      const Result.success(true);

  @override
  Future<Result<bool>> reportThread(
    int threadId, {
    required ForumReportReason reason,
    String? details,
  }) async => const Result.success(true);

  @override
  Future<Result<ForumPostModel>> createPost(
    int threadId, {
    required String body,
    int? parentId,
  }) async => Result.success(
    ForumPostModel.fromJson({
      'id': 50,
      'body': body,
      'parentId': parentId,
      'author': {'id': 'u1', 'name': 'Asha Sharma'},
      'createdAt': '2026-07-27T09:30:00.000Z',
    }),
  );

  @override
  Future<Result<ForumPostModel>> updatePost(
    int postId, {
    String? body,
    bool? isAnswer,
  }) async => Result.success(
    ForumPostModel.fromJson({
      'id': postId,
      'body': body ?? 'edited',
      'isAnswer': isAnswer ?? false,
      'author': {'id': 'u1', 'name': 'Asha Sharma'},
    }),
  );

  @override
  Future<Result<bool>> deletePost(int postId) async =>
      const Result.success(true);

  @override
  Future<Result<bool>> votePost(int postId, {required bool up}) async =>
      const Result.success(true);

  @override
  Future<Result<bool>> reportPost(
    int postId, {
    required ForumReportReason reason,
    String? details,
  }) async => const Result.success(true);
}

/// Sizes the test viewport to a real phone (375×812 @1x) so ScreenUtil's
/// `.sp`/`.w` scale 1:1 with the 375-wide design — otherwise the default
/// 800×600 surface scales fonts ~2× and manufactures false overflows.
/// An [ApiClient] that records what was asked for and answers from a script,
/// so a service's own query parameters can be asserted without a network.
class _RecordingApiClient extends ApiClient {
  final List<({String path, Map<String, dynamic>? query})> calls = [];

  /// Paths answered with a 404, to drive a service's fallback path.
  final Set<String> notFound = {};

  @override
  Future<Result<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic json) parser,
    CancelToken? cancelToken,
  }) async {
    calls.add((path: path, query: queryParameters));
    if (notFound.contains(path)) {
      return const Result.failure(
        ServerFailure(statusCode: 404, message: 'Not found'),
      );
    }
    return Result.success(parser(const <dynamic>[]));
  }
}

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Hosts [child] under ScreenUtilInit + a one-route GoRouter so
/// BaseScaffoldWrapper's ScreenUtil and go_router lookups resolve.
Widget _host(Widget child, {double textScale = 1.0}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        // The app's nav shell provides this above every screen, and any course
        // card renders a WishlistHeartButton that reads it. Without it here,
        // a test that shows a course card dies on ProviderNotFoundException
        // rather than on whatever it was actually asserting. `.value`, because
        // the cubit is an app-wide singleton and must survive the route.
        builder: (context, state) => BlocProvider<WishlistCubit>.value(
          value: locator<WishlistCubit>(),
          child: child,
        ),
      ),
    ],
  );
  return ScreenUtilInit(
    designSize: const Size(375, 812),
    builder: (context, _) => MaterialApp.router(
      theme: lightTheme(context),
      routerConfig: router,
      // Mirrors the app's own text-scale clamp (see `app.dart`), so a
      // layout test at 1.3 exercises the largest scale the app will draw.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
}

/// Hosts the login screen with a `home` route present so its Skip →
/// `goNamed(home)` navigation resolves.
Widget _loginHost() {
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        name: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        name: AppRoutes.home,
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('HOME'))),
      ),
    ],
  );
  return ScreenUtilInit(
    designSize: const Size(375, 812),
    builder: (context, _) =>
        MaterialApp.router(theme: lightTheme(context), routerConfig: router),
  );
}

/// The login-only tabs now gate on auth — sign a fake user in so their content
/// renders in tests.
void _signIn() => locator<AuthCubit>().onAuthenticated(
  const AuthUser(id: 'u1', email: 'asha@example.com', name: 'Asha Sharma'),
);

/// Drop to a guest session — "not authenticated", without hitting the network
/// that a real signOut() would.
void _asGuest() => locator<AuthCubit>().continueAsGuest();

/// A store whose read never completes — stands in for a wedged Android
/// Keystore/EncryptedSharedPreferences channel, which *blocks* rather than
/// throwing (so a try/catch around it is no defence at all).
class _HangingOnboardingStore implements OnboardingStore {
  @override
  Future<bool> hasCompleted() => Completer<bool>().future;

  @override
  Future<void> markCompleted() async {}
}

/// Help & support content, so the screen lays out a contact card and FAQs
/// rather than an empty state.
class _FakeSupportService implements SupportService {
  @override
  Future<Result<List<FaqModel>>> fetchFaqs() async => Result.success([
    FaqModel.fromJson({
      'id': 1,
      'question': 'How do I get a refund if I change my mind about a course?',
      'answer':
          'Open the payment from My Transactions and tap Request a '
          'refund within 7 days of paying.',
      'category': 'Payments',
    }),
    FaqModel.fromJson({
      'id': 2,
      'question': 'Where is my certificate?',
      'answer': 'Profile → Certificates, once the last class ends.',
      'category': 'Courses',
    }),
  ]);

  @override
  Future<Result<ContactInfoModel>> fetchContact() async => Result.success(
    ContactInfoModel.fromJson({
      'phone': '+977 9800000000',
      'whatsapp': '+977 9800000000',
      'email': 'support@coursefisher.com',
      'address': 'Putalisadak, Kathmandu, Nepal',
      'supportHours': 'Sun–Fri, 9 AM – 6 PM',
    }),
  );

  /// `GET /customer-care`, in the server's display order — deliberately not
  /// alphabetical, so a client-side sort would show.
  @override
  Future<Result<List<CustomerCareContactModel>>> fetchCustomerCare() async =>
      Result.success([
        for (final json in [
          {
            'id': 2,
            'label': 'Payments helpline',
            'channel': 'phone',
            'value': '+977 9800000000',
            'description': 'Payment and refund questions',
            'availableHours': 'Sun-Fri, 9:00 AM - 6:00 PM',
          },
          {
            'id': 1,
            'label': 'Chat with us',
            'channel': 'whatsapp',
            'value': '+977 9811111111',
          },
          {
            'id': 3,
            'label': 'Visit us',
            'channel': 'pigeon',
            'value': 'Putalisadak, Kathmandu',
          },
        ])
          CustomerCareContactModel.fromJson(json),
      ]);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // setupLocator() fires AuthCubit.bootstrap(), which reads the token from
    // flutter_secure_storage — stub its channel so the read returns null (no
    // session) instead of throwing MissingPluginException in the harness.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
    AppConfig.init();
    await setupLocator();
    locator
      ..unregister<AuthService>()
      ..registerLazySingleton<AuthService>(_FakeAuthService.new)
      ..unregister<AuthUserCache>()
      ..registerLazySingleton<AuthUserCache>(InMemoryAuthUserCache.new)
      ..unregister<AuthCubit>()
      ..registerLazySingleton<AuthCubit>(
        () => AuthCubit(locator<AuthService>(), locator<AuthUserCache>()),
      )
      ..unregister<LearningService>()
      ..registerLazySingleton<LearningService>(_FakeLearningService.new)
      ..unregister<WishlistService>()
      ..registerLazySingleton<WishlistService>(_FakeWishlistService.new)
      ..unregister<AdvertisementService>()
      ..registerLazySingleton<AdvertisementService>(
        _FakeAdvertisementService.new,
      )
      ..unregister<AdvertisementCubit>()
      ..registerLazySingleton<AdvertisementCubit>(
        () => AdvertisementCubit(locator<AdvertisementService>()),
      )
      ..unregister<ProfileService>()
      ..registerLazySingleton<ProfileService>(_FakeProfileService.new)
      ..unregister<HomeService>()
      ..registerLazySingleton<HomeService>(_FakeHomeService.new)
      ..unregister<LearnService>()
      ..registerLazySingleton<LearnService>(_FakeLearnService.new)
      ..unregister<ChatService>()
      ..registerLazySingleton<ChatService>(_FakeChatService.new)
      ..unregister<ForumService>()
      ..registerLazySingleton<ForumService>(_FakeForumService.new)
      ..unregister<PaymentService>()
      ..registerLazySingleton<PaymentService>(_FakePaymentService.new)
      ..unregister<RefundService>()
      ..registerLazySingleton<RefundService>(_FakeRefundService.new)
      ..unregister<SupportService>()
      ..registerLazySingleton<SupportService>(_FakeSupportService.new);
  });

  testWidgets('My Learning renders enrollments with progress', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const MyLearningScreen()));
    await tester.pump(); // kick off load()
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('My Learning'), findsOneWidget);
    // Appears in both the Continue-learning hero and the enrollment list.
    expect(find.text('Flutter From Scratch'), findsWidgets);
    expect(find.text('CONTINUE LEARNING'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wishlist renders saved courses grid', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    final cubit = locator<WishlistCubit>();
    await tester.pumpWidget(
      _host(
        BlocProvider<WishlistCubit>.value(
          value: cubit..ensureLoaded(),
          child: const WishlistScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Wishlist'), findsOneWidget);
    expect(find.text('UI/UX'), findsOneWidget);
    expect(find.text('2 saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Regression: the grid holds only two cards, so it doesn't overflow a phone
  // viewport. Without AlwaysScrollableScrollPhysics there is nothing to
  // overscroll and the RefreshIndicator never fires — pull-to-refresh looks
  // wired up but silently does nothing on exactly the short lists users have.
  testWidgets('Wishlist pull-to-refresh refetches on a short grid', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    final service = locator<WishlistService>() as _FakeWishlistService;
    final cubit = locator<WishlistCubit>();
    await tester.pumpWidget(
      _host(
        BlocProvider<WishlistCubit>.value(
          value: cubit..ensureLoaded(),
          child: const WishlistScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final before = service.fetchCount;
    await tester.fling(find.byType(GridView), const Offset(0, 320), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(
      service.fetchCount,
      greaterThan(before),
      reason: 'the pull did not reach the RefreshIndicator',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wishlist heart toggle removes an item optimistically', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    final cubit = locator<WishlistCubit>();
    await cubit.load();
    expect(cubit.isWishlisted(3), isTrue);

    await tester.pumpWidget(
      _host(
        BlocProvider<WishlistCubit>.value(
          value: cubit,
          child: const WishlistScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Tap the heart on the first saved card.
    await tester.tap(find.byIcon(Icons.favorite_rounded).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(cubit.isWishlisted(3), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Profile renders header and settings menu', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(
        BlocProvider<WishlistCubit>.value(
          value: locator<WishlistCubit>(),
          child: const ProfileScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Asha Sharma'), findsOneWidget);
    expect(find.text('asha@example.com'), findsOneWidget);
    // "Edit profile" appears as both the header button and a menu tile.
    expect(find.text('Edit profile'), findsWidgets);
    // Higher-up menu items are laid out; "Log out" lives below the ListView
    // fold and is built lazily, so it isn't asserted here.
    expect(find.text('Learning preferences'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('ProfileCubit.updateProfile echoes edited bio into state', () async {
    final cubit = locator<ProfileCubit>();
    await cubit.load();
    final failure = await cubit.updateProfile(bio: 'Building apps');
    expect(failure, isNull);
    expect(cubit.state.profile?.bio, 'Building apps');
  });

  test('ProfileCubit.savePreferences stores selected ids', () async {
    final cubit = locator<ProfileCubit>();
    final failure = await cubit.savePreferences([1, 4, 7]);
    expect(failure, isNull);
    expect(cubit.state.preferences, [1, 4, 7]);
  });

  test('logout resets the cached profile and wishlist singletons', () async {
    final profile = locator<ProfileCubit>();
    final wishlist = locator<WishlistCubit>();
    await profile.load();
    await wishlist.load();
    expect(profile.state.profile, isNotNull);
    expect(wishlist.state.items, isNotEmpty);

    profile.reset();
    wishlist.reset();

    expect(profile.state.status, ProfileStatus.initial);
    expect(profile.state.profile, isNull);
    expect(wishlist.state.items, isEmpty);
  });

  testWidgets('Course detail renders premium hero, content and CTA', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _asGuest(); // exercise the signed-out (locked) state
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Flutter From Scratch'), findsWidgets);
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('Course curriculum'), findsOneWidget);
    expect(find.text('Enroll now'), findsOneWidget);
    // Not signed in: the Explore links stay gated behind purchase. (The
    // "Unlocks after enrollment" panel that used to sit here isn't asserted —
    // the whole Explore block is currently commented out in `_Sheet`.)
    expect(find.text('Ratings & reviews'), findsNothing);
    // Curriculum now renders vertically: offer card + expandable day modules.
    // No more "Offer", "D1", "D2" tab labels.
    expect(find.text('Offer'), findsNothing);
    expect(find.text('D1'), findsNothing);
    expect(find.text('D2'), findsNothing);

    // Offers belong to the day-wise list inside the course, never to the
    // course page — the backend only sends them to enrolled students anyway.
    expect(
      find.text('You will get first 2 live classes for free'),
      findsNothing,
    );
    expect(find.text('OFFER'), findsNothing);
    expect(find.text("I'm interested"), findsNothing);

    // The ad rides in the same feed and renders from the same `offerData`,
    // dressed as an ad and pointing off-platform. No `onPay` on this screen —
    // buying happens at the pinned CTA bar, not in a card.
    await tester.ensureVisible(find.text('New: Data Science Bootcamp'));
    await tester.pump();
    expect(find.text('AD'), findsOneWidget);
    expect(find.text('Enrollment closes Friday.'), findsOneWidget);
    expect(find.text('Learn more'), findsOneWidget);

    // The curriculum is the course's own sections, summarised and listed. Live
    // classes belong to the learn screen and are no longer duplicated here.
    expect(find.text('2 sections · 2 lessons'), findsOneWidget);
    expect(find.text('Getting started'), findsOneWidget);
    expect(find.text('Free preview'), findsOneWidget); // `isFree` section
    expect(find.text('Widgets 101'), findsOneWidget);
    expect(find.text('HTML5 & Semantic Markup'), findsNothing);

    // The first section opens on arrival: a playable free-preview lesson with
    // its runtime, and a locked one alongside it.
    await tester.ensureVisible(find.text('Getting started'));
    await tester.pump();
    expect(find.text('HTML & CSS Crash Course'), findsOneWidget);
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('5:20'), findsOneWidget);
    expect(find.text('JavaScript Essentials'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);

    // Collapsing it takes both lessons away.
    await tester.tap(find.text('Getting started'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('HTML & CSS Crash Course'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Payment screen: status and amount lead, the itemised record follows',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final payments = locator<PaymentService>() as _FakePaymentService;
      payments.transactionsByCourse[19] = PaymentTransactionModel.fromJson({
        'id': 70,
        'status': 'completed',
        'courseId': 19,
        'courseTitle': 'The Complete Full-Stack Web Development Bootcamp',
        'amount': '0',
        'originalAmount': '1125.00',
        'discountAmount': '1125.00',
        'createdAt': '2026-08-16T05:23:00.000Z',
        'reviewedAt': '2026-08-16T05:23:00.000Z',
      });
      addTearDown(payments.transactionsByCourse.clear);

      await tester.pumpWidget(
        _host(const TransactionDetailScreen(courseId: 19)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // The hero answers "what happened, and for how much" on its own.
      expect(find.text('COMPLETED'), findsOneWidget);
      expect(find.text('Free'), findsWidgets);
      // …with the itemised record under its own heading below it.
      expect(find.text('Payment details'), findsOneWidget);
      expect(find.text('#70'), findsOneWidget);
      expect(find.text('Rs. 1125'), findsOneWidget);
      expect(find.text('- Rs. 1125'), findsOneWidget);
      expect(find.text('Paid amount'), findsOneWidget);
      // The course is a labelled way through to the course itself.
      expect(find.text('Course'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Payment screen: a fresh paid order offers a refund, and filing one turns '
    'the card into its status',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final payments = locator<PaymentService>() as _FakePaymentService;
      final refunds = locator<RefundService>() as _FakeRefundService;
      payments.transactionsByCourse[21] = PaymentTransactionModel.fromJson({
        'id': 88,
        'status': 'completed',
        'courseId': 21,
        'courseTitle': 'Flutter From Scratch',
        'amount': '1125.00',
        // Two days old — comfortably inside the 7-day refund window.
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 2))
            .toIso8601String(),
      });
      addTearDown(payments.transactionsByCourse.clear);
      addTearDown(refunds.refundsByTransaction.clear);
      addTearDown(refunds.requests.clear);

      await tester.pumpWidget(
        _host(const TransactionDetailScreen(courseId: 21)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // The rules are on the card, not hidden behind the button.
      expect(find.text('Refund'), findsOneWidget);
      expect(find.text(RefundPolicy.criteria.first), findsOneWidget);

      final requestButton = find.text('Request a refund');
      await tester.ensureVisible(requestButton);
      await tester.pump();
      await tester.tap(requestButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // The sheet restates the rules before asking for a reason.
      expect(find.text('Why are you requesting a refund?'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).last,
        'Enrolled by mistake',
      );
      await tester.pump();
      // The sheet scrolls: rules, reason box and the review note push the
      // button below the fold on a 812pt phone.
      await tester.ensureVisible(find.text('Submit request'));
      await tester.pump();
      await tester.tap(find.text('Submit request'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Filed, not refunded — the closing view says who moves next.
      expect(find.text('Refund requested'), findsOneWidget);
      expect(refunds.requests.single.transactionId, 88);
      expect(refunds.requests.single.reason, 'Enrolled by mistake');

      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Back on the screen, the offer has become a status — no re-fetch.
      expect(find.text('Under review'), findsOneWidget);
      expect(find.text('Request a refund'), findsNothing);
      expect(find.text('Enrolled by mistake'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Payment screen: an order past the refund window says why, with no way to '
    'request one',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final payments = locator<PaymentService>() as _FakePaymentService;
      payments.transactionsByCourse[22] = PaymentTransactionModel.fromJson({
        'id': 89,
        'status': 'completed',
        'courseId': 22,
        'courseTitle': 'Flutter From Scratch',
        'amount': '1125.00',
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 30))
            .toIso8601String(),
      });
      addTearDown(payments.transactionsByCourse.clear);

      await tester.pumpWidget(
        _host(const TransactionDetailScreen(courseId: 22)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Refunds for this order'), findsOneWidget);
      expect(find.text('Request a refund'), findsNothing);
      expect(
        find.textContaining('refund window for this payment has closed'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Payment screen: a decided refund shows the reviewer\'s response',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final payments = locator<PaymentService>() as _FakePaymentService;
      final refunds = locator<RefundService>() as _FakeRefundService;
      payments.transactionsByCourse[23] = PaymentTransactionModel.fromJson({
        'id': 90,
        'status': 'refunded',
        'courseId': 23,
        'courseTitle': 'Flutter From Scratch',
        'amount': '1125.00',
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 3))
            .toIso8601String(),
      });
      refunds.refundsByTransaction[90] = RefundModel.fromJson({
        'id': 12,
        'status': 'approved',
        'transactionId': 90,
        'reason': 'Course schedule clashes with my job',
        'adminRemarks': 'Approved — we will call you today.',
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 2))
            .toIso8601String(),
      });
      addTearDown(payments.transactionsByCourse.clear);
      addTearDown(refunds.refundsByTransaction.clear);

      await tester.pumpWidget(
        _host(const TransactionDetailScreen(courseId: 23)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // The order's own hero reads `refunded` rather than falling through to
      // the raw status string.
      expect(find.text('REFUNDED'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Response from our team'), findsOneWidget);
      expect(find.text('Approved — we will call you today.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: the receipt action opens the payment page addressed by '
    'course, not a bottom sheet',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final payments = locator<PaymentService>() as _FakePaymentService;
      payments.courseLookups.clear();

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const CourseDetailScreen(courseId: 1),
          ),
          GoRoute(
            path: AppRoutes.transactionForCoursePath,
            name: AppRoutes.transactionForCourse,
            builder: (context, state) => Scaffold(
              body: Center(
                child: Text('TX PAGE ${state.pathParameters['courseId']}'),
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (context, _) => MaterialApp.router(
            theme: lightTheme(context),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byIcon(Icons.receipt_long_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // A pushed route, addressed by course — no sheet in between.
      expect(find.text('TX PAGE 1'), findsOneWidget);
      expect(find.text('Bills & Payment Proof'), findsNothing);
      // Course detail itself no longer asks for the order: with the bill card
      // gone it had nothing to show for it, so the lookup happens on the
      // payment screen and nowhere else.
      expect(payments.courseLookups, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: an offer card is not drawn on the course page, so nothing '
    'can post /respond from here',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final home = locator<HomeService>() as _FakeHomeService;
      home.offerResponses.clear();

      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Offers are answered from the day-wise list inside the course — see
      // the Learn screen "Offer" tab test — not from the marketing page.
      expect(
        find.text('You will get first 2 live classes for free'),
        findsNothing,
      );
      expect(find.text("I'm interested"), findsNothing);
      expect(home.offerResponses, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: pending_verification shows "Payment under review" and '
    'tapping it surfaces a snackbar instead of reopening checkout',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('In review'), findsOneWidget);
      expect(find.text('Your payment is in review'), findsOneWidget);
      // Still locked — a manual proof under review isn't "purchased" yet.
      expect(find.text('Ratings & reviews'), findsNothing);

      await tester.tap(find.text('Your payment is in review'));
      await tester.pump();

      expect(find.textContaining('Your payment is in review'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: the meta list states delivery mode, class window and '
    'cohort dates',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The cards have carried the timetable for a while; the detail page —
      // where the decision to buy is actually made — used to show none of it.
      // The short line under the title, from `short_description`.
      expect(find.text('Ship real apps, not toy demos.'), findsOneWidget);
      expect(find.text('Online course'), findsOneWidget);
      expect(find.text('Classes 6:00 AM - 8:00 AM'), findsOneWidget);
      expect(find.text('12 Jan - 9 Mar 2026 · 8 weeks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: the rating histogram keeps "100%" on one line and links '
    'each populated row to its filtered reviews',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.ensureVisible(find.text('Student feedback'));
      await tester.pump();

      // Twice on purpose: the rating line under the title and the big average
      // in this section. The count beside it is new — and singular.
      expect(find.text('3.0'), findsNWidgets(2));
      expect(find.text('1 rating'), findsOneWidget);
      expect(find.text('(1 rating)'), findsOneWidget);

      // One line. A wrapped "100" + "%" was two, which is what pushed the row
      // out of shape; bodySmall is ~16-17dp tall at this viewport.
      expect(find.text('100%'), findsOneWidget);
      expect(tester.getSize(find.text('100%')).height, lessThan(24));

      // A row with reviews behind it is tappable (it deep-links into the
      // filtered list); the four empty rows are inert, because there'd be
      // nothing on the other side of the tap.
      expect(find.widgetWithText(InkWell, '100%'), findsOneWidget);
      expect(find.widgetWithText(InkWell, '0%'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  // Both controls are pink and bold by default, sitting one above the other
  // under a pinned pink "Go to course" bar — three matching pills. The link
  // has to read as a link, not as a second button.
  testWidgets(
    'Course detail: the reviews link is not a twin of the Rate button',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 23)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // An enrolled student sees both, plus the pinned primary CTA.
      expect(find.text('Rate this course'), findsOneWidget);
      expect(find.text('See all reviews'), findsOneWidget);
      expect(find.text('Go to course'), findsOneWidget);

      final scheme = Theme.of(
        tester.element(find.text('See all reviews')),
      ).colorScheme;
      final link = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('See all reviews'),
          matching: find.byType(TextButton),
        ),
      );
      final linkColor = link.style?.foregroundColor?.resolve(<WidgetState>{});
      expect(linkColor, scheme.onSurface);
      expect(linkColor, isNot(scheme.primary));
      expect(tester.takeException(), isNull);
    },
  );

  // Both halves of the same failure: a student the server considers enrolled
  // being shown an Enroll button, which `POST /enrollments/intent` can only
  // answer with `409 Already enrolled in this course`. One half is a status
  // word the parser didn't know; the other is a preview that doesn't mention
  // the enrollment at all.
  // The bar's trial layout puts an OutlinedButton in a Row, and the theme's
  // `minimumSize: Size.fromHeight(...)` is an infinite width — the bar threw
  // "BoxConstraints forces an infinite width" and drew as a blank white block
  // with no way into the course, right after "Start free trial".
  testWidgets('The customer-care button opens the admin\'s contacts, in '
      'order', (tester) async {
    _usePhoneViewport(tester);
    // Every BaseScaffoldWrapper screen carries the button; a bare one keeps
    // this about the button, not about whichever screen hosts it.
    await tester.pumpWidget(
      _host(const BaseScaffoldWrapper(body: SizedBox.expand())),
    );
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Customer care'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Payments helpline'), findsOneWidget);
    expect(find.text('Sun-Fri, 9:00 AM - 6:00 PM'), findsOneWidget);
    expect(find.text('Chat with us'), findsOneWidget);
    // An unknown channel is shown as plain text, not dropped.
    expect(find.text('Visit us'), findsOneWidget);
    // The number that used to be hardcoded into the button is gone.
    expect(find.text('9705478100'), findsNothing);
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(y('Payments helpline'), lessThan(y('Chat with us')));
    expect(y('Chat with us'), lessThan(y('Visit us')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Course detail: on the free trial, the bar still lays out '
      'with "Pay installment" and "Go to course"', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 40)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('Pay installment'), findsOneWidget);
    expect(find.text('Go to course'), findsOneWidget);
  });

  testWidgets('Course detail: a completed enrollment still reads as owned, '
      'not as "never enrolled"', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 25)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Go to course'), findsOneWidget);
    expect(find.text('Enrolled'), findsOneWidget);
    expect(find.text('Enroll now'), findsNothing);
    expect(find.text('Enroll for free'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Course detail: the enrollment lookup overrides a preview that forgot '
    'to mention it',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      // Course 26's preview sends `myEnrollmentStatus: null` on a free course
      // — the exact payload that drew "Price / Free / Enroll for free" over a
      // student who was already in.
      final learning = locator<LearningService>() as _FakeLearningService;
      learning.courseEnrollment = EnrollmentModel.fromJson({
        'id': 77,
        'status': 'active',
        // Deliberately `free`, not `full`: on a wholly free course there is
        // no upgrade left to sell, so the access type can't be what decides.
        'accessType': 'free',
        'courseId': 26,
      });
      addTearDown(() => learning.courseEnrollment = null);

      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 26)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Go to course'), findsOneWidget);
      expect(find.text('Enroll for free'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: a guest is never asked for an enrollment lookup',
    (tester) async {
      _usePhoneViewport(tester);
      _asGuest();
      // `GET /enrollments/course/:id` is session-protected — calling it for a
      // guest buys a guaranteed 401, and the preview already answers for them.
      final learning = locator<LearningService>() as _FakeLearningService;
      learning.courseEnrollment = EnrollmentModel.fromJson({
        'id': 77,
        'status': 'active',
        'accessType': 'full',
        'courseId': 26,
      });
      addTearDown(() => learning.courseEnrollment = null);

      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 26)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Enroll for free'), findsOneWidget);
      expect(find.text('Go to course'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: "Enroll now" on a paid course opens the payment method '
    'picker (manual/QR only — eSewa is switched off)',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Enroll now'));
      await tester.pump(); // open the bottom sheet
      await tester.pump(const Duration(milliseconds: 300)); // sheet animation

      expect(find.text('Checkout'), findsOneWidget);
      expect(find.text('Coupon code (optional)'), findsOneWidget);
      expect(find.text('Manual transaction (pay via QR)'), findsOneWidget);
      // The gateway row is commented out of PaymentMethodSheet for now.
      expect(find.text('Pay with eSewa'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: a course whose enrollment has closed refuses checkout and '
    'says why',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 24)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The bar stops advertising a price it can't take and names the reason.
      expect(find.text('Enrollment'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Enrollment closed'), findsOneWidget);
      expect(find.text('Enroll now'), findsNothing);
      expect(find.text('Total'), findsNothing);

      // Tapping explains itself instead of opening a checkout the enrollment
      // intent would refuse.
      await tester.tap(find.text('Enrollment closed'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Checkout'), findsNothing);
      expect(
        find.textContaining('Enrollment for this course is closed'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: a priced course with a Rs. 0 bundle advertises "Free" '
    'instead of its total',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 3)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The bar reads Price/Free + "Enroll for free", not Total/Rs. 999 +
      // "Enroll now" — there is a way into this course at no cost.
      expect(find.text('Price'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('Enroll for free'), findsOneWidget);
      expect(find.text('Enroll now'), findsNothing);
      expect(find.text('Total'), findsNothing);

      // The paid options are still reachable: this is a priced course, so the
      // CTA must open the picker rather than enrolling outright.
      await tester.tap(find.text('Enroll for free'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Checkout'), findsOneWidget);
      // With a free trial plus one paid bundle, that bundle *is* the purchase
      // — it reads as "Full course" and no synthetic full-course card doubles it.
      expect(find.text('Full course'), findsOneWidget);
      expect(find.text('CORE'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Checkout sheet: the Rs. 0 bundle is preselected — header reads Rs. 0, the '
    'gateway picker is replaced by a free notice and the CTA offers the trial',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 3)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Enroll for free'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // FREE is the default selection, so the header totals Rs. 0 (not the
      // course's own price) and nothing asks how to pay.
      expect(find.text('Rs. 0'), findsWidgets);
      expect(find.text('No payment needed'), findsOneWidget);
      expect(
        find.textContaining("You'll be enrolled in Free trial"),
        findsOneWidget,
      );
      expect(find.text('Start a free trial'), findsOneWidget);
      expect(find.text('Manual transaction (pay via QR)'), findsNothing);
      expect(find.text('Coupon code (optional)'), findsNothing);

      // Selecting a paid bundle brings the payment step back and the header
      // follows the selection.
      await tester.tap(find.text('Full course'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Rs. 200'), findsWidgets);
      expect(find.text('Manual transaction (pay via QR)'), findsOneWidget);
      expect(find.text('Coupon code (optional)'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Start a free trial'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('CourseModuleModel parses status, lock and action affordances', () {
    final recorded = CourseModuleModel.fromJson({
      'id': 14,
      'title': 'HTML5',
      'status': 'completed',
      'recordedClassUrl': 'https://youtu.be/pQN-pnXPaVg',
      'isUnlocked': true,
    });
    expect(recorded.isCompleted, isTrue);
    expect(recorded.isLocked, isFalse);
    expect(recorded.hasRecording, isTrue);
    expect(recorded.isPlayable, isTrue);
    expect(recorded.isOffer, isFalse);

    final lockedLive = CourseModuleModel.fromJson({
      'id': 21,
      'title': 'MongoDB',
      'status': 'scheduled',
      'joinClassUrl': 'https://meet.google.com/abc-defg-hij',
      'isUnlocked': false,
    });
    expect(lockedLive.isScheduled, isTrue);
    expect(lockedLive.isLocked, isTrue);
    expect(lockedLive.hasLiveClass, isTrue);
    expect(lockedLive.isPlayable, isFalse); // locked → not actionable

    // The flat `/modules` feed interleaves promo "offer" cards with the
    // actual day content — these are excluded from day-tab numbering.
    final offer = CourseModuleModel.fromJson({
      'id': 27,
      'title': 'You will get first 2 live classes for free',
      'type': 'offer',
      'offerData': {
        'image': 'https://example.com/offer.webp',
        'layout': 'info',
      },
      'status': 'completed',
      'isAdminCreated': false,
      'isUnlocked': true,
      'hasResponded': false,
    });
    expect(offer.isOffer, isTrue);
    expect(offer.offerData?.image, 'https://example.com/offer.webp');
    expect(offer.hasResponded, isFalse);
  });

  test('CourseDetailState splits slot cards out of the day-tab list', () {
    CourseModuleModel day(int id, String title) => CourseModuleModel.fromJson({
      'id': id,
      'title': title,
      'status': 'completed',
      'isUnlocked': true,
    });
    CourseModuleModel slot(int id, String type) => CourseModuleModel.fromJson({
      'id': id,
      'title': 'Free live classes',
      'type': type,
      'isUnlocked': true,
    });
    // Deliberately interleaved, mirroring the real API order.
    final state = CourseDetailState(
      status: CourseDetailStatus.success,
      modules: [
        slot(27, 'offer'),
        slot(28, 'notification'),
        day(16, 'JS'),
        day(15, 'CSS'),
        day(14, 'HTML'),
      ],
    );

    // Neither the notice nor the offer is a course-page banner — both belong
    // to the daily section inside the course, not to someone deciding
    // whether to buy.
    expect(state.promoModules.map((m) => m.id), isEmpty);
    // ...and it isn't a day either.
    expect(state.dayModules.map((m) => m.title), ['JS', 'CSS', 'HTML']);
  });

  test('LearnState gives a notice its own row in the day strip', () {
    CourseModuleModel module(int id, {String? type}) =>
        CourseModuleModel.fromJson({
          'id': id,
          'title': 'M$id',
          'type': ?type,
          'status': 'completed',
          'isUnlocked': true,
        });
    final state = LearnState(
      status: LearnStatus.success,
      modules: [
        module(27, type: 'offer'),
        module(16),
        module(28, type: 'notification'),
        module(15),
      ],
    );

    // The notice keeps its place between the classes...
    expect(state.dayStripModules.map((m) => m.id), [27, 16, 28, 15]);
    // ...without being numbered as a day — D1/D2 stay continuous around it.
    expect(moduleTabLabels(state.dayStripModules), [
      'Offer',
      'D1',
      'Notice',
      'D2',
    ]);
    expect(state.dayModules.map((m) => m.id), [16, 15]);
  });

  test('CourseDetailState gates content on login and Explore on purchase', () {
    const guest = CourseDetailState(
      status: CourseDetailStatus.success,
      isLoggedIn: false,
    );
    expect(guest.contentUnlocked, isFalse);
    expect(guest.hasPurchased, isFalse);

    const loggedIn = CourseDetailState(
      status: CourseDetailStatus.success,
      isLoggedIn: true,
    );
    expect(loggedIn.contentUnlocked, isTrue);
    expect(loggedIn.hasPurchased, isFalse);

    final purchased = CourseDetailState(
      status: CourseDetailStatus.success,
      isLoggedIn: true,
      course: CourseModel.fromJson(
        _courseJson(1, 'Bootcamp')..['myEnrollmentStatus'] = 'active',
      ),
    );
    expect(purchased.hasPurchased, isTrue);
  });

  testWidgets('showSnackBarThen shows the message, then runs action', (
    tester,
  ) async {
    var ran = false;
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    ctx.showSnackBarThen(
      'Log in to access course content',
      action: () => ran = true,
      delay: const Duration(milliseconds: 100),
    );
    await tester.pump();

    // Message is visible immediately; the action hasn't fired yet.
    expect(find.text('Log in to access course content'), findsOneWidget);
    expect(ran, isFalse);

    await tester.pump(const Duration(milliseconds: 150));
    expect(ran, isTrue);
  });

  testWidgets('Login shows Skip and enters guest mode on tap', (tester) async {
    _usePhoneViewport(tester);
    final auth = locator<AuthCubit>();
    await tester.pumpWidget(_loginHost());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(auth.state.isGuest, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Login-only tab shows the sign-in gate for guests', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _asGuest();
    await tester.pumpWidget(_host(const MyLearningScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Guests see the gate, not the tab's real content.
    expect(find.text('Start learning'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('My Learning'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // ── Advertisements ──────────────────────────────────────────────────────
  // `GET /advertisements` feeds Home and course detail from one shared
  // inventory, and the screen/course matching happens client-side because the
  // server's own filters can't express it (its `courseId` filter is an exact
  // match, so it drops global ads).
  testWidgets('Home shows its sponsored placements, labelled as such', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(
        MultiBlocProvider(
          providers: [
            BlocProvider<HomeCubit>.value(
              value: locator<HomeCubit>()..ensureLoaded(),
            ),
            BlocProvider<AdvertisementCubit>.value(
              value: locator<AdvertisementCubit>()..ensureLoaded(),
            ),
          ],
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The top placement, with its paid-placement disclosure.
    expect(_adTitled('Graphic Design with ai'), findsOneWidget);
    expect(find.text('Sponsored'), findsWidgets);

    // Course-detail ads must not leak onto Home.
    expect(_adTitled('Every course promo'), findsNothing);
    expect(_adTitled('Course one only'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Every documented `placement` needs a slot to land in. This started as a
  // comment claiming the bottom ad was merely "below the fold" — it wasn't,
  // Home had no bottom strip at all and the ad was drawn nowhere.
  testWidgets('every home placement has a slot that actually renders', (
    tester,
  ) async {
    // Tall viewport so the whole lazily-built list is laid out at once and
    // "below the fold" can't be mistaken for "absent".
    tester.view.physicalSize = const Size(375, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    _signIn();

    await tester.pumpWidget(
      _host(
        MultiBlocProvider(
          providers: [
            BlocProvider<HomeCubit>.value(
              value: locator<HomeCubit>()..ensureLoaded(),
            ),
            BlocProvider<AdvertisementCubit>.value(
              value: locator<AdvertisementCubit>()..ensureLoaded(),
            ),
          ],
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(_adTitled('Graphic Design with ai'), findsOneWidget, reason: 'top');
    expect(_adTitled('Bottom of home'), findsOneWidget, reason: 'bottom');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Course detail shows global and own-course ads, never another '
      "course's", (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // This course already carries its own promo slot card, so each slot is
    // capped at one — and in the `top` slot the ad pinned to *this* course
    // wins over the one that runs on every course.
    expect(_adTitled('Course one only'), findsOneWidget);
    expect(_adTitled('Every course promo'), findsNothing);
    // Ad 5 belongs to course 9. This is precisely the case the server filter
    // gets wrong, so it is the one worth pinning down.
    expect(_adTitled('Course nine only'), findsNothing);
    // Home's ads stay on Home.
    expect(_adTitled('Graphic Design with ai'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every course-detail placement has a slot that renders', (
    tester,
  ) async {
    // Tall viewport: _Sheet is a Column so everything builds, but this keeps
    // "off screen" from being confused with "no slot".
    tester.view.physicalSize = const Size(375, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    _signIn();

    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 5)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // One ad per placement, each in its own slot — before this, course detail
    // had a single strip and every placement piled into it.
    expect(_adTitled('Course top ad'), findsOneWidget, reason: 'top');
    expect(_adTitled('Course inline ad'), findsOneWidget, reason: 'inline');
    expect(_adTitled('Course bottom ad'), findsOneWidget, reason: 'bottom');
    // Still never another course's.
    expect(_adTitled('Course nine only'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('course detail asks the server for that course, and still shows '
      'the rows the filter misses', (tester) async {
    tester.view.physicalSize = const Size(375, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    _signIn();

    // Fresh cubit and service: the shared ones are warm from the tests above,
    // and "did this page hit the wire" is exactly the question a warm cache
    // would answer wrongly.
    final ads = _FakeAdvertisementService();
    locator
      ..unregister<AdvertisementService>()
      ..registerLazySingleton<AdvertisementService>(() => ads)
      ..unregister<AdvertisementCubit>()
      ..registerLazySingleton<AdvertisementCubit>(
        () => AdvertisementCubit(locator<AdvertisementService>()),
      );
    addTearDown(() {
      locator
        ..unregister<AdvertisementService>()
        ..registerLazySingleton<AdvertisementService>(
          _FakeAdvertisementService.new,
        )
        ..unregister<AdvertisementCubit>()
        ..registerLazySingleton<AdvertisementCubit>(
          () => AdvertisementCubit(locator<AdvertisementService>()),
        );
    });

    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 11)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The request the page is supposed to make — once, not once per slot.
    expect(ads.screenRequests, ['course-detail']);
    // Ad 9 is the only row spelled the way the query asks, so seeing it is
    // proof the page used that response rather than the cached inventory.
    expect(_adTitled('Fresh course eleven promo'), findsOneWidget);
    // ...and ad 3 is spelled `course_detail`, so the literal match missed it
    // entirely. It renders because the inventory is still merged in — which
    // is the whole reason a guessed token is safe to send.
    expect(_adTitled('Every course promo'), findsOneWidget);
    expect(_adTitled('Course nine only'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an ad page names its destination before sending you there', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(const AdvertisementDetailScreen(id: 1, seed: null)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Ad 1'), findsOneWidget);
    expect(find.text('Sponsored'), findsWidgets);
    expect(find.text('Visit site'), findsOneWidget);
    // The host is spelled out, so the outbound tap is an informed one.
    expect(find.text('Opens www.knowlary.com in your browser'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home renders welcome header, serif hero and sections', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    // HomeCubit is now shared above the nav shell, so host it explicitly.
    await tester.pumpWidget(
      _host(
        MultiBlocProvider(
          providers: [
            BlocProvider<HomeCubit>.value(
              value: locator<HomeCubit>()..ensureLoaded(),
            ),
            BlocProvider<AdvertisementCubit>.value(
              value: locator<AdvertisementCubit>()..ensureLoaded(),
            ),
          ],
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump(); // kick off loadDashboard()
    await tester.pump(const Duration(milliseconds: 300));

    // Header greets the signed-in user by name (see _signIn()).
    expect(find.text('Welcome, Asha Sharma'), findsOneWidget);
    expect(find.text('Edit interest'), findsOneWidget);
    // Serif hero headline (falls back to this when banners are empty).
    expect(find.text('Boost your value'), findsOneWidget);
    // The sections render, and as rails. ("Popular courses" is below the fold
    // on a phone and the list is lazy — the tall-viewport test covers it.)
    expect(find.text('Recommended for you'), findsOneWidget);
    expect(find.byType(CourseRail), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a course section with nothing in it hides its header too', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    _FakeHomeService.emptyCourseSections = true;
    addTearDown(() => _FakeHomeService.emptyCourseSections = false);

    await tester.pumpWidget(
      _host(
        MultiBlocProvider(
          providers: [
            BlocProvider<HomeCubit>.value(
              value: locator<HomeCubit>()..loadDashboard(),
            ),
            BlocProvider<AdvertisementCubit>.value(
              value: locator<AdvertisementCubit>()..ensureLoaded(),
            ),
          ],
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    // Past the state switcher's cross-fade, or the outgoing child is still in
    // the tree and every finder sees the previous dashboard.
    await tester.pump(const Duration(milliseconds: 800));

    // A header with nothing underneath is worse than no section.
    expect(find.text('Recommended for you'), findsNothing);
    expect(find.text('Featured courses'), findsNothing);
    // Popular keeps its header and says so in words, because the category
    // chips filter it — an empty result there is an answer, not an absence.
    expect(find.text('No courses to show yet.'), findsOneWidget);
    expect(find.text('Boost your value'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Regression: HomeCubit was a `registerFactory`, so every resolution handed
  // back a fresh `initial` cubit. The nav shell resolves it inside `build`, so
  // each router refresh (any auth-state change) and each return from a
  // non-shell route restarted the whole dashboard fetch — Home and Explore
  // dropping to skeletons — and leaked the previous instance.
  test('HomeCubit is shared, so ensureLoaded only fetches once', () async {
    final first = locator<HomeCubit>();
    expect(identical(locator<HomeCubit>(), first), isTrue);

    await first.ensureLoaded();
    expect(first.state.status, HomeStatus.success);
    // A second resolution must not re-enter `initial` and refetch.
    await locator<HomeCubit>().ensureLoaded();
    expect(locator<HomeCubit>().state.status, HomeStatus.success);

    // Sign-out drops it back so the next account doesn't inherit the feed.
    locator<HomeCubit>().reset();
    expect(locator<HomeCubit>().state.status, HomeStatus.initial);
  });

  testWidgets('Explore renders top searches and browse categories', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    // Explore reads the same shared HomeCubit as Home for its categories.
    await tester.pumpWidget(
      _host(
        BlocProvider<HomeCubit>.value(
          value: locator<HomeCubit>()..ensureLoaded(),
          child: const ExploreScreen(),
        ),
      ),
    );
    await tester.pump(); // kick off loadDashboard()
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Top searches'), findsOneWidget);
    expect(find.text('python'), findsOneWidget); // a static keyword chip
    expect(find.text('Browse categories'), findsOneWidget);
    // Category rows come from the shared HomeCubit's fetched categories.
    expect(find.text('Development'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Explore is accessible to guests without login', (tester) async {
    _usePhoneViewport(tester);
    _asGuest();
    // Guests can browse Explore and see the full category list.
    await tester.pumpWidget(
      _host(
        BlocProvider<HomeCubit>.value(
          value: locator<HomeCubit>()..ensureLoaded(),
          child: const ExploreScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Top searches'), findsOneWidget);
    expect(find.text('Browse categories'), findsOneWidget);
    expect(find.text('Development'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Instructor profile fetches GET /instructors/:id and renders', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    await tester.pumpWidget(
      _host(const InstructorProfileScreen(instructorId: 'ins_1')),
    );
    await tester.pump(); // kick off load()
    await tester.pump(const Duration(milliseconds: 300));

    // Data comes from _FakeHomeService.fetchInstructor. The response names
    // nobody, so a deep link falls back to the teacher on the first embedded
    // course rather than showing a nameless profile.
    // Once in the header, once on each of the two course cards.
    expect(find.text('Ram Karki'), findsWidgets);
    expect(find.text('I build devs, not just apps.'), findsOneWidget);
    expect(find.text('About me'), findsOneWidget);
    expect(find.text('My courses (2)'), findsOneWidget);
    expect(find.text('Docker Deep Dive'), findsWidgets);
    // Withheld while the real figure is small enough to undersell the
    // instructor — the fake sends 77,166 precisely so a re-enabled row would
    // be impossible to miss here.
    expect(find.text('Total students'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Instructor profile keeps the photo the profile endpoint omits', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    // What "View profile" on course detail hands over.
    final seed = InstructorModel.fromJson({
      'id': 'ins_1',
      'name': 'Piyush Garg',
      'image': 'https://cdn.coursefisher.com/instructors/ins_1.jpg',
    });

    await tester.pumpWidget(
      _host(InstructorProfileScreen(instructorId: 'ins_1', seed: seed)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // A seed means no cold loader: the page had something to draw from the
    // first frame.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // The response's bio and stats are there...
    expect(find.text('I build devs, not just apps.'), findsOneWidget);
    expect(find.text('My courses (2)'), findsOneWidget);
    // ...and the name and photo the response omits are still the seed's. This
    // is the regression: replacing the model wholesale blanked both.
    expect(find.text('Piyush Garg'), findsOneWidget);
    final avatar = tester.widget<AdaptiveImage>(
      find.byType(AdaptiveImage).first,
    );
    expect(avatar.imageUrl, seed.avatarUrl);
    expect(tester.takeException(), isNull);
  });

  // ── Home layout ───────────────────────────────────────────────────────────
  // Two complaints, both about vertical space the user never asked for: a
  // rail sized for a worst case its cards never reach, and a gap left behind
  // by a section that hid itself.

  testWidgets('a rail is exactly as tall as its tallest card', (tester) async {
    tester.view.physicalSize = const Size(375, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // One card with everything (rating row + Bestseller badge) and one with
    // neither — the live catalogue is all of the second kind.
    final tall = CourseModel.fromJson(
      _courseJson(1, 'Entrance Preparation Class For Finland  - English')
        ..addAll({'avgRating': 4.5, 'isFeatured': true}),
    );
    final short = CourseModel.fromJson(
      _courseJson(2, 'Graphic Design with AI')
        ..addAll({'avgRating': null, 'isFeatured': false}),
    );

    await tester.pumpWidget(
      _host(
        Scaffold(
          body: ListView(
            children: [
              CourseRail(
                itemCount: 2,
                itemBuilder: (context, i) =>
                    CourseCard(course: i == 0 ? tall : short),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final railHeight = tester.getSize(find.byType(CourseRail)).height;
    final tallHeight = tester.getSize(find.byType(CourseCard).at(0)).height;
    final shortHeight = tester.getSize(find.byType(CourseCard).at(1)).height;

    // The regression: the rail used to be a `SizedBox(height: 316)` chosen for
    // the worst case, so on live data it ended 108 logical pixels below the
    // last thing a card drew.
    expect(railHeight, tallHeight, reason: 'rail = its tallest card');
    expect(
      shortHeight,
      lessThan(tallHeight),
      reason: 'a card sizes to its own content, it does not stretch',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a promo slot that hides itself leaves no gap behind', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    _signIn();

    // `/banners` is empty in practice and the ad inventory can be too. With
    // both collapsed, every separator written as their *sibling* is drawn over
    // nothing — which is what this measures.
    locator
      ..unregister<AdvertisementService>()
      ..registerLazySingleton<AdvertisementService>(
        () => _FakeAdvertisementService(noAds: true),
      )
      ..unregister<AdvertisementCubit>()
      ..registerLazySingleton<AdvertisementCubit>(
        () => AdvertisementCubit(locator<AdvertisementService>()),
      );
    addTearDown(() {
      locator
        ..unregister<AdvertisementService>()
        ..registerLazySingleton<AdvertisementService>(
          _FakeAdvertisementService.new,
        )
        ..unregister<AdvertisementCubit>()
        ..registerLazySingleton<AdvertisementCubit>(
          () => AdvertisementCubit(locator<AdvertisementService>()),
        );
    });

    await tester.pumpWidget(
      _host(
        MultiBlocProvider(
          providers: [
            BlocProvider<HomeCubit>.value(
              value: locator<HomeCubit>()..ensureLoaded(),
            ),
            BlocProvider<AdvertisementCubit>.value(
              value: locator<AdvertisementCubit>()..ensureLoaded(),
            ),
          ],
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Sponsored'), findsNothing, reason: 'both slots empty');

    // The header above the two collapsed slots, and the hero below them.
    final headerBottom = tester
        .getBottomLeft(find.text('Edit interest'))
        .dy;
    final heroTop = tester.getTopLeft(find.text('Boost your value')).dy;
    final gap = heroTop - headerBottom;

    // One gap, not three. Before this, the banner slot's separator and the
    // one after the ad strip both survived their sections collapsing, so the
    // hero sat two extra `spacingLg`s down the page.
    expect(
      gap,
      lessThan(AppConstants.spacingLg * 2),
      reason: 'collapsed sections left $gap logical pixels of nothing behind',
    );
    expect(gap, greaterThan(0), reason: 'still separated from the header');
    expect(tester.takeException(), isNull);
  });

  testWidgets('every course section on Home scrolls sideways', (tester) async {
    tester.view.physicalSize = const Size(375, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    _signIn();

    await tester.pumpWidget(
      _host(
        MultiBlocProvider(
          providers: [
            BlocProvider<HomeCubit>.value(
              value: locator<HomeCubit>()..ensureLoaded(),
            ),
            BlocProvider<AdvertisementCubit>.value(
              value: locator<AdvertisementCubit>()..ensureLoaded(),
            ),
          ],
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Recommended, Featured and Popular. Popular was a vertical Column of
    // CourseListTile and grew the page with the catalogue.
    expect(find.byType(CourseRail), findsNWidgets(3));
    expect(
      find.byType(CourseListTile),
      findsNothing,
      reason: 'no list of courses on Home stacks vertically',
    );
    expect(find.text('Popular courses'), findsOneWidget);

    // Every section puts the same gap between its heading and its content.
    // Popular's was 12 where the others were 16 — a `spacingXs` plus a
    // per-branch padding, which also gave its error card 4 and its empty line
    // 28. Comparing sections rather than asserting a number keeps this honest
    // if the house measurement ever changes.
    //
    // The rails are in layout order: Recommended, Featured, Popular.
    double gapAbove(int railIndex, String heading) =>
        tester.getTopLeft(find.byType(CourseRail).at(railIndex)).dy -
        tester.getBottomLeft(find.text(heading)).dy;

    expect(
      gapAbove(2, 'Popular courses'),
      gapAbove(0, 'Recommended for you'),
      reason: 'one header-to-content gap across sections',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Featured course card renders large-photo card', (tester) async {
    _usePhoneViewport(tester);
    final course = CourseModel.fromJson(_courseJson(9, 'Featured AI Course'));
    await tester.pumpWidget(
      _host(Scaffold(body: FeaturedCourseCard(course: course))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Featured AI Course'), findsOneWidget);
    // _courseJson sets isFeatured: true → Bestseller badge.
    expect(find.text('Bestseller'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('CourseModel parses the /preview payload (HTML, lessons, status)', () {
    final json = _courseJson(19, 'Full-Stack Bootcamp')
      ..addAll({
        'description': '<p>From your first <code>&lt;div&gt;</code>.</p>',
        'whatYouWillLearn':
            '<ul><li>Semantic HTML &amp; CSS</li><li>React hooks</li></ul>',
        'requirements': '<ul><li>A laptop</li></ul>',
        'myEnrollmentStatus': 'active',
        'enrolledCount': 1,
        'teacher': {
          'id': 't9',
          'name': 'Nabin Dhami ',
          'stats': {'coursesCount': 5, 'studentsCount': 5, 'avgRating': 5},
        },
        'sections': [
          {
            'id': 47,
            'title': 'Frontend Foundations',
            'order': 0,
            'isFree': true,
            'lessons': [
              {
                'id': 89,
                'title': 'HTML & CSS Crash Course',
                'type': 'video',
                'isFreePreview': true,
                'videoUrl': 'https://example.com/v',
                'videoDuration': 320,
              },
            ],
          },
        ],
      });
    final course = CourseModel.fromJson(json);

    // HTML rich text is flattened for the plain-text UI.
    expect(course.descriptionText, 'From your first <div>.');
    expect(course.whatYouWillLearn, ['Semantic HTML & CSS', 'React hooks']);
    expect(course.requirements, ['A laptop']);
    // Enrollment status + nested stats/lessons.
    expect(course.myEnrollmentStatus, MyEnrollmentStatus.active);
    expect(course.teacher?.coursesCount, 5);
    expect(course.teacher?.name, 'Nabin Dhami'); // trimmed
    expect(course.sections!.single.isFree, isTrue);
    final lesson = course.sections!.single.lessons.single;
    expect(lesson.title, 'HTML & CSS Crash Course');
    expect(lesson.isPlayablePreview, isTrue);
    expect(lesson.formattedDuration, '5:20');
  });

  test('lesson lock state follows videoUrl, not isFreePreview', () {
    CourseLessonSummary lessonWith({
      String? videoUrl,
      bool freePreview = false,
    }) => CourseLessonSummary.fromJson({
      'id': 1,
      'title': 'Lesson',
      'type': 'video',
      'isFreePreview': freePreview,
      'videoUrl': videoUrl,
    });

    // The server strips videoUrl for lessons you may not watch — that, not the
    // free-preview flag, is the unlock signal.
    final locked = lessonWith(videoUrl: null);
    expect(locked.isLocked, isTrue);
    expect(locked.isPlayable, isFalse);

    // Playable but not badged as a preview (e.g. an enrolled student).
    final owned = lessonWith(videoUrl: 'https://youtube.com/watch?v=abc');
    expect(owned.isPlayable, isTrue);
    expect(owned.isPlayablePreview, isFalse);

    // Free preview with a real URL → playable and badged.
    final preview = lessonWith(
      videoUrl: 'https://youtube.com/watch?v=abc',
      freePreview: true,
    );
    expect(preview.isPlayablePreview, isTrue);

    // Flagged free preview but no URL → still locked, no false affordance.
    expect(lessonWith(videoUrl: null, freePreview: true).isLocked, isTrue);
    // Blank string counts as no URL.
    expect(lessonWith(videoUrl: '  ').isLocked, isTrue);
  });

  test('youtubeVideoId handles every link shape the backend sends', () {
    // watch?v= (what /preview returns), with and without extra params.
    expect(
      youtubeVideoId('https://www.youtube.com/watch?v=pQN-pnXPaVg'),
      'pQN-pnXPaVg',
    );
    expect(
      youtubeVideoId('https://www.youtube.com/watch?v=Zi-Q0t4gMC8&t=42s'),
      'Zi-Q0t4gMC8',
    );
    // Short links, embeds, shorts.
    expect(youtubeVideoId('https://youtu.be/pQN-pnXPaVg'), 'pQN-pnXPaVg');
    expect(youtubeVideoId('https://www.youtube.com/embed/abc123'), 'abc123');
    expect(youtubeVideoId('https://www.youtube.com/shorts/xyz789'), 'xyz789');

    // Non-YouTube / junk → null, so the caller falls back to an external open.
    expect(youtubeVideoId('https://example.com/video.mp4'), isNull);
    expect(youtubeVideoId(null), isNull);
    expect(youtubeVideoId(''), isNull);
  });

  test('CourseDetailState purchase gate follows myEnrollmentStatus', () {
    CourseDetailState stateFor(Object? status) => CourseDetailState(
      status: CourseDetailStatus.success,
      isLoggedIn: true,
      course: CourseModel.fromJson(
        _courseJson(19, 'Bootcamp')..['myEnrollmentStatus'] = status,
      ),
    );

    // active → owned; payment_pending → not owned, but flagged; null → neither.
    expect(stateFor('active').hasPurchased, isTrue);
    expect(stateFor('active').isPaymentPending, isFalse);
    expect(stateFor('active').isPendingVerification, isFalse);

    expect(stateFor('payment_pending').hasPurchased, isFalse);
    expect(stateFor('payment_pending').isPaymentPending, isTrue);
    expect(stateFor('payment_pending').isPendingVerification, isFalse);

    // pending_verification (manual/QR proof awaiting admin review) → not
    // owned, distinct from a gateway-pending payment.
    expect(stateFor('pending_verification').hasPurchased, isFalse);
    expect(stateFor('pending_verification').isPaymentPending, isFalse);
    expect(stateFor('pending_verification').isPendingVerification, isTrue);

    expect(stateFor(null).hasPurchased, isFalse);
    expect(stateFor(null).isPaymentPending, isFalse);
    expect(stateFor(null).isPendingVerification, isFalse);
  });

  test('CourseDetailState closes enrollment only for people still outside', () {
    CourseDetailState stateFor({Object? enrollmentOpen, Object? status}) {
      final json = _courseJson(19, 'Bootcamp')..['myEnrollmentStatus'] = status;
      if (enrollmentOpen == null) {
        json.remove('enrollmentOpen');
      } else {
        json['enrollmentOpen'] = enrollmentOpen;
      }
      return CourseDetailState(
        status: CourseDetailStatus.success,
        isLoggedIn: true,
        course: CourseModel.fromJson(json),
      );
    }

    // A missing field leaves the course buyable — a payload that forgot to send
    // it must not lock every student out.
    expect(stateFor().course!.enrollmentOpen, isTrue);
    expect(stateFor().isEnrollmentClosed, isFalse);
    expect(stateFor(enrollmentOpen: true).isEnrollmentClosed, isFalse);
    expect(stateFor(enrollmentOpen: false).isEnrollmentClosed, isTrue);

    // Closing the door doesn't affect anyone already through it: owners keep
    // "Go to course", and a payment in flight keeps its own CTA.
    expect(
      stateFor(enrollmentOpen: false, status: 'active').isEnrollmentClosed,
      isFalse,
    );
    expect(
      stateFor(
        enrollmentOpen: false,
        status: 'payment_pending',
      ).isEnrollmentClosed,
      isFalse,
    );
    expect(
      stateFor(
        enrollmentOpen: false,
        status: 'pending_verification',
      ).isEnrollmentClosed,
      isFalse,
    );

    // No course loaded yet (the skeleton) isn't "closed".
    expect(const CourseDetailState().isEnrollmentClosed, isFalse);
  });

  testWidgets('Learn screen renders player and module sub-tabs', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(
        const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
      ),
    );
    await tester.pump(); // kick off load()
    await tester.pump(const Duration(milliseconds: 400)); // settle content

    // Header (selected module) and the sub-tab bar. The Live Classes/Course
    // Content mode toggle is disabled for now (Live Classes only).
    expect(find.text('JavaScript Fundamentals & the DOM'), findsOneWidget);
    expect(find.text('Live Classes'), findsNothing);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Assignments'), findsOneWidget);
    // Course progress from /progress, spelled out by the labelled strip.
    expect(find.text('Your progress'), findsOneWidget);
    expect(find.text('3 of 10 classes'), findsOneWidget);
    // Notes tab content loaded for the selected module.
    expect(find.text('Debugging with the console'), findsOneWidget);

    // Tabs follow the /modules order — the promo card is tab 1 ("Offer"), the
    // two classes are D1 and D2. The screen still opens on a class, not the ad.
    // The class time gets a panel of its own in the hero — module 16 carries a
    // startTime, so the clock face is showing. (The formatted time itself is
    // local-timezone dependent, hence the icon.)
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);

    expect(find.text('Offer'), findsOneWidget);
    // D1 twice: the tab plus the hero badge echoing the selected class.
    expect(find.text('D1'), findsNWidgets(2));
    expect(find.text('D2'), findsOneWidget);
    expect(find.text('D3'), findsNothing);
    expect(
      find.text('You will get first 2 live classes for free'),
      findsNothing,
    );

    // Opening the Offer tab swaps the class body for the ad.
    await tester.tap(find.text('Offer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('OFFER'), findsOneWidget);
    expect(
      find.text('You will get first 2 live classes for free'),
      findsOneWidget,
    );
    expect(find.text('JavaScript Fundamentals & the DOM'), findsNothing);

    await tester.tap(find.text('D2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('React.js: Components, Hooks & State'), findsOneWidget);
    expect(find.text('JavaScript Fundamentals & the DOM'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // A class only enters `scheduled` on the day it runs, so that status is the
  // app's "today" signal — it has to be findable in a strip of identical day
  // chips, and spelled out in words where a bare date would make the student
  // do the arithmetic.
  // A course with no published classes has nothing to select, so nothing ever
  // calls `ModuleContentCubit.load` — the sub-tabs used to shimmer forever on
  // the cubit's untouched `idle` state.
  // The reviewer's report (5 Oct 2026): a notice created between two days was
  // showing on top of every class. It is one row of its own in the day strip,
  // and its content shows only when that row is opened.
  testWidgets('a notice is its own row in the day strip, not inside a class', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();

    // Course page: neither the offer nor the notice shows.
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('You will get first 2 live classes for free'),
      findsNothing,
    );
    expect(find.text('Our Teacher will be absent today'), findsNothing);
    expect(tester.takeException(), isNull);

    // Inside the course: a chip in the strip, and nothing drawn over the class
    // the screen opened on.
    await tester.pumpWidget(
      _host(const LearnScreen(courseId: 24, courseTitle: 'PTE Academic')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Notice'), findsOneWidget, reason: 'day-strip chip');
    expect(find.text('Our Teacher will be absent today'), findsNothing);
    expect(find.text('NOTICE'), findsNothing);

    // Opening the row shows the notice on its own.
    await tester.ensureVisible(find.text('Notice'));
    await tester.tap(find.text('Notice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Our Teacher will be absent today'), findsOneWidget);
    expect(find.text('NOTICE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learn screen says a class-less course is empty, not loading', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(const LearnScreen(courseId: 22, courseTitle: 'PTE Academic')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('This course has no classes yet.'), findsOneWidget);
    // The skeleton is what used to sit here indefinitely.
    expect(find.byType(ShimmerBox), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("Learn screen marks today's class as Today", (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(
        const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // D1 is scheduled and unlocked: the hero says "Today", not "Scheduled" —
    // once on the status pill, once as the day under the clock.
    expect(find.text('Today'), findsNWidgets(2));
    expect(find.text('Scheduled'), findsNothing);
    // One glyph in the hero pill, one on the D1 tab. D2 is scheduled too but
    // locked, so its chip keeps the padlock.
    expect(find.byIcon(Icons.today_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

    // Two heartbeats: the hero badge and D1's chip badge.
    expect(find.byType(SoftPulse), findsNWidgets(2));

    // The strip opens on today's class, and the open chip is the one drawn
    // large — every other chip rests at one size, the offer tile included.
    Size chip(String label) => tester.getSize(
      find
          .ancestor(
            of: find.descendant(
              of: find.byType(LearnDayStrip),
              matching: find.text(label),
            ),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(chip('D1').height, greaterThan(chip('D2').height));
    expect(chip('D2').height, chip('Offer').height);

    // D2 is today too, but locked. It still says so — a student wants to know
    // today's class exists — yet the badge drops to a quiet wash and stops
    // blinking, because there's nothing behind it to tap. Only D1's chip
    // badge is left pulsing.
    await tester.tap(find.text('D2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Today'), findsWidgets);
    expect(find.byType(SoftPulse), findsOneWidget);
    // The size went with the selection.
    expect(chip('D2').height, greaterThan(chip('D1').height));
    expect(tester.takeException(), isNull);
  });

  // Coming back on the afternoon of day 10: D10 already ran this morning, so
  // it reads `completed` like D9 and the server's pick has moved on to D11 —
  // only the date says which class is today's. The strip opens with D10 large
  // and dead centre (on its very first frame, not after a hop), and every
  // later pick glides into the same spot.
  testWidgets('the day strip opens centred on today and re-centres on a pick', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    final now = DateTime.now();
    String at(DateTime t) => t.toUtc().toIso8601String();
    _FakeLearnService.datedModules = [
      for (var d = 1; d <= 14; d++)
        {
          'id': d,
          'courseId': 21,
          'title': 'Day $d',
          'type': 'regular',
          'isUnlocked': true,
          if (d < 10) ...{
            'status': 'completed',
            'liveStartedAt': at(now.subtract(Duration(days: 10 - d))),
          } else if (d == 10) ...{
            'status': 'completed',
            'liveStartedAt': at(DateTime(now.year, now.month, now.day, 8, 15)),
          } else ...{
            'status': 'scheduled',
            'isCurrent': d == 11,
          },
        },
    ];
    addTearDown(() => _FakeLearnService.datedModules = const []);

    await tester.pumpWidget(
      _host(const LearnScreen(courseId: 21, courseTitle: 'Data Science')),
    );
    await tester.pump();

    Finder label(String text) => find.descendant(
      of: find.byType(LearnDayStrip),
      matching: find.text(text),
    );
    double offCentre(String text) =>
        (tester.getCenter(label(text)).dx - 375 / 2).abs();
    Size chip(String text) => tester.getSize(
      find.ancestor(of: label(text), matching: find.byType(DecoratedBox)).first,
    );

    expect(offCentre('D10'), lessThan(1), reason: 'centred from frame one');
    await tester.pump(const Duration(milliseconds: 400));
    expect(offCentre('D10'), lessThan(1));
    expect(chip('D10').width, greaterThan(chip('D9').width));
    expect(chip('D10').width, greaterThan(chip('D11').width));

    await tester.tap(label('D12'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(offCentre('D12'), lessThan(1));
    expect(chip('D12').width, greaterThan(chip('D10').width));
    expect(find.text('Day 12'), findsOneWidget, reason: 'the hero followed');
    expect(tester.takeException(), isNull);
  });

  // A locked day is a day the student hasn't paid for, and the player is where
  // they run into it — so the lock notice comes with the price of the way out
  // rather than a dead end pointing back at the course page.
  testWidgets('Learn screen sells the installment behind a locked class', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(
        const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // D1 is owned, so no unlock CTA is anywhere near it.
    expect(find.textContaining('Unlock for'), findsNothing);

    await tester.tap(find.text('D2')); // module 17 — locked
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The lock names the installment that covers this class and prices it.
    expect(find.text('Locked for now'), findsOneWidget);
    expect(find.textContaining('Deep Dive covers this class'), findsOneWidget);
    expect(find.text('Unlock for Rs. 5500'), findsOneWidget);

    await tester.tap(find.text('Unlock for Rs. 5500'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The checkout sheet opens on the installments alone — buying the whole
    // course again isn't on the menu for someone already inside it.
    expect(find.text('Choose an installment'), findsOneWidget);
    expect(find.text('Full course'), findsNothing);
    // Foundations is already paid for: listed, badged, and not for sale.
    expect(find.text('Foundations'), findsOneWidget);
    expect(find.text('Owned'), findsOneWidget);
    final owned = tester.widget<InkWell>(
      find
          .ancestor(
            of: find.text('Foundations'),
            matching: find.byType(InkWell),
          )
          .first,
    );
    expect(owned.onTap, isNull);
    // The one they don't own is selectable and drives the total.
    expect(find.text('Deep Dive'), findsOneWidget);
    expect(find.text('Rs. 5500'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Unmount so the sheet's route and the player's tickers go with it.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // A `payment` slot is the one card with something to sell, and the player
  // already owns a checkout — so it opens the installment sheet in place
  // rather than handing the student to a browser, whatever `ctaUrl` says.
  testWidgets('Learn screen: a payment card checks out inside the app', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(
        const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Its own tab, named for its type — not a day slot.
    await tester.ensureVisible(find.text('Payment'));
    await tester.pump();
    await tester.tap(find.text('Payment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('PAYMENT'), findsOneWidget);
    expect(find.text('Unlock the advanced track'), findsOneWidget);
    expect(
      find.text('Continue past this point for Rs. 5,500.'),
      findsOneWidget,
    );
    // The card names no price, so the section states exactly what's being
    // bought: the next unowned installment, its size and its cost.
    expect(find.text('Deep Dive'), findsOneWidget);
    expect(find.text('Unlocks 1 class'), findsOneWidget);
    // In-app checkout wins over the admin's link.
    expect(find.text('Pay Rs. 5500'), findsOneWidget);

    await tester.tap(find.text('Pay Rs. 5500'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Choose an installment'), findsOneWidget);
    // Foundations is already paid for; the sheet opens on the one that isn't.
    expect(find.text('Owned'), findsOneWidget);
    expect(find.text('Deep Dive'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // `layout: "choices"` is a poll: one tap is the whole interaction, and the
  // option's own id — not its index — is what goes back to the API.
  testWidgets('Learn screen: an offer\'s choices post the picked option', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    final learn = locator<LearnService>() as _FakeLearnService;
    learn.offerResponses.clear();

    await tester.pumpWidget(
      _host(
        const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.ensureVisible(find.text('Offer'));
    await tester.pump();
    await tester.tap(find.text('Offer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The choices arrive with the detail fetch, not the list.
    expect(find.text('OFFER'), findsOneWidget);
    expect(find.text('Count me in'), findsOneWidget);
    expect(find.text('Maybe later'), findsOneWidget);
    // A poll has no separate submit — the option is the button.
    expect(find.text("I'm interested"), findsNothing);

    await tester.tap(find.text('Count me in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(learn.offerResponses, [
      (
        courseId: 19,
        moduleId: 27,
        choiceId: '2b31a91a-859c-4d48-b1da-200bd06df8f0',
      ),
    ]);
    // Answered: the list freezes and says so.
    expect(find.text('Response recorded'), findsOneWidget);
    final row = tester.widget<InkWell>(
      find
          .ancestor(
            of: find.text('Maybe later'),
            matching: find.byType(InkWell),
          )
          .first,
    );
    expect(row.onTap, isNull);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'Learn screen opens on today\'s class, and a finished class retires '
    'its join link while one with neither link says so',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(
        _host(const LearnScreen(courseId: 20, courseTitle: 'Link rules')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Opens on D2, the class scheduled for today — not D1, which has already
      // wrapped. Neither of its links is published: say that plainly rather
      // than promising a recording.
      // v1#4: a disabled "Join the class" with the reason under it.
      expect(find.text('Join the class'), findsOneWidget);
      expect(
        find.text(
          'The class joining link will be available at the scheduled class '
          'time.',
        ),
        findsOneWidget,
      );
      expect(find.text('Join class'), findsNothing);
      expect(find.text('Watch recording'), findsNothing);

      await tester.tap(find.text('D1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // `status: completed` with a live link and `recordedClassUrl: ""` — the
      // class is over, so the stale join link is retired for the completed
      // note rather than offered as if the class were still on.
      expect(find.text('Live class is already completed'), findsOneWidget);
      expect(find.text('Join class'), findsNothing);
      expect(find.text('Watch recording'), findsNothing);
      expect(find.text('Join the class'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Learn screen leaves a locked class unfetched and says so in its tabs',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final learn = locator<LearnService>() as _FakeLearnService;
      learn.contentFetches.clear();

      await tester.pumpWidget(
        _host(
          const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Opens on module 16 (unlocked) — that one does go to the network.
      expect(learn.contentFetches, contains(16));

      // D2 is module 17, `isUnlocked: false`.
      await tester.tap(find.text('D2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(learn.contentFetches, isNot(contains(17)));
      // The Notes tab explains the lock rather than claiming the class is empty.
      expect(find.text('No notes for this class yet.'), findsNothing);
      expect(
        find.text('This class unlocks when your enrollment is active.'),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Learn screen: dragging a tab list scrolls the class card away with it',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(
        _host(
          const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final hero = find.text('JavaScript Fundamentals & the DOM');
      final before = tester.getTopLeft(hero).dy;

      // Drag inside the Notes list. The header is a sibling of that list, so
      // unless the two scrolls are coordinated it doesn't move at all.
      await tester.drag(
        find.text('Debugging with the console'),
        const Offset(0, -180),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.getTopLeft(hero).dy, lessThan(before));
      // The sub-tab bar stays put while the card underneath it slides away.
      expect(find.text('Notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Learn screen refetches a day\'s detail on every pick, but never a locked one',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      final learn = locator<LearnService>() as _FakeLearnService;
      learn.detailFetches.clear();

      await tester.pumpWidget(
        _host(
          const LearnScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // The list payload carries no link — D1's own `joinClassUrl` arrives from
      // `/courses/19/modules/16`, and the hero swaps to it.
      expect(learn.detailFetches, [16]);
      expect(find.text('Join class'), findsOneWidget);
      expect(find.text('Join the class'), findsNothing);

      // D2 (module 17) is locked: no detail call, and it stays locked — the
      // detail payload omits `isUnlocked`, so a naive overwrite would unlock it.
      await tester.tap(find.text('D2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(learn.detailFetches, isNot(contains(17)));
      expect(find.text('Locked for now'), findsOneWidget);
      expect(find.text('Join class'), findsNothing);

      // Coming back to D1 asks again: its link, schedule and status can all
      // have moved on while the screen was open.
      await tester.tap(find.text('D1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(learn.detailFetches, [16, 16]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ClassCountdown only counts a class down on the day itself', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final now = DateTime.now();

    // Later today → a live countdown.
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: ClassCountdown(startsAt: now.add(const Duration(minutes: 2))),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Starts in'), findsOneWidget);

    // Under way → counts towards the end instead.
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: ClassCountdown(
            startsAt: now.subtract(const Duration(minutes: 5)),
            endsAt: now.add(const Duration(minutes: 20)),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Ends in'), findsOneWidget);

    // Another day, and a class already finished, both render nothing.
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: ClassCountdown(startsAt: now.add(const Duration(days: 1))),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Starts in'), findsNothing);

    await tester.pumpWidget(
      _host(
        Scaffold(
          body: ClassCountdown(
            startsAt: now.subtract(const Duration(hours: 2)),
            endsAt: now.subtract(const Duration(hours: 1)),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('in'), findsNothing);
    expect(tester.takeException(), isNull);

    // Tear the widget down so its ticker is cancelled with it.
    await tester.pumpWidget(_host(const Scaffold()));
    await tester.pump();
  });

  test(
    'LearnCubit selects first unlocked module and reflects a submission',
    () async {
      final cubit = LearnCubit(_FakeLearnService());
      await cubit.load(19, courseTitle: 'Bootcamp');

      // Auto-selects the first unlocked module (16), Live Classes mode.
      expect(cubit.state.status, LearnStatus.success);
      expect(cubit.state.mode, LearnMode.liveClasses);
      expect(cubit.state.selectedModuleId, 16);
      expect(cubit.state.submissionFor(4), isNull); // none yet

      final ok = await cubit.submitAssignment(
        4,
        notes: 'https://github.com/me/repo',
      );
      expect(ok, isTrue);
      expect(cubit.state.submissionFor(4)?.status, 'submitted');
      expect(cubit.state.submissionFor(4)?.notes, 'https://github.com/me/repo');

      await cubit.close();
    },
  );

  // Coming back mid-cohort, a student wants the day they're on. Course 20's
  // D1 has already wrapped and D2 is scheduled for today, so the screen opens
  // on D2 — the same chip the tab strip pulses — rather than the first
  // unlocked class in the list.
  test("LearnCubit opens on today's class, not the first one", () async {
    final cubit = LearnCubit(_FakeLearnService());
    await cubit.load(20, courseTitle: 'Link rules');

    expect(cubit.state.selectedModuleId, 42);
    await cubit.close();
  });

  // A deep link still wins: tapping a class reminder for another day opens
  // that day, today or not.
  test('a deep-linked module still beats the auto-pick', () async {
    final cubit = LearnCubit(_FakeLearnService());
    await cubit.load(20, courseTitle: 'Link rules', initialModuleId: 41);

    expect(cubit.state.selectedModuleId, 41);
    await cubit.close();
  });

  // The live payload dates every day with `liveStartedAt` and leaves the
  // status `completed` the moment a class ends — so "today" has to be read off
  // the date, not the status, or a class that ran this morning stops counting
  // as today's by lunchtime.
  group('LearnCubit picks the day by date', () {
    Map<String, dynamic> day(int id, DateTime at) => {
      'id': id,
      'courseId': 21,
      'title': 'Day $id',
      'status': 'completed',
      'liveStartedAt': at.toUtc().toIso8601String(),
      'liveEndedAt': at.add(const Duration(hours: 2)).toUtc().toIso8601String(),
      'isUnlocked': true,
    };

    Future<int?> openedOn(List<Map<String, dynamic>> days) async {
      _FakeLearnService.datedModules = days;
      final cubit = LearnCubit(_FakeLearnService());
      await cubit.load(21, courseTitle: 'Data Science');
      final id = cubit.state.selectedModuleId;
      await cubit.close();
      return id;
    }

    tearDown(() => _FakeLearnService.datedModules = const []);

    test("opens on the class dated today, however it's marked", () async {
      final now = DateTime.now();
      expect(
        await openedOn([
          day(1, now.subtract(const Duration(days: 14))),
          day(2, now.subtract(const Duration(days: 7))),
          // Ran this morning, already `completed` — still today's class.
          day(3, now.subtract(const Duration(hours: 3))),
          day(4, now.add(const Duration(days: 7))),
        ]),
        3,
      );
    });

    test('otherwise opens on the next class due to start', () async {
      final now = DateTime.now();
      expect(
        await openedOn([
          day(1, now.subtract(const Duration(days: 14))),
          day(2, now.add(const Duration(days: 9))),
          day(3, now.add(const Duration(days: 2))), // the closest one ahead
          day(4, now.add(const Duration(days: 16))),
        ]),
        3,
      );
    });

    test('a wrapped cohort opens on its last class', () async {
      final now = DateTime.now();
      expect(
        await openedOn([
          day(1, now.subtract(const Duration(days: 28))),
          day(2, now.subtract(const Duration(days: 21))),
          day(3, now.subtract(const Duration(days: 14))),
          day(4, now.subtract(const Duration(days: 7))),
        ]),
        4,
      );
    });

    // The real `/courses/1/modules` payload with day 5 moved onto today's
    // date. Every class is still `completed` — including that one, which ran
    // this morning — so only the date can single it out.
    test('the live cohort opens on the day dated today', () async {
      final now = DateTime.now();
      expect(
        await openedOn([
          for (final (i, at) in [
            '2026-06-22T03:15:00.000Z',
            '2026-06-29T15:21:34.294Z',
            '2026-07-06T15:21:34.979Z',
            '2026-07-13T15:21:35.673Z',
            DateTime(
              now.year,
              now.month,
              now.day,
              8,
              15,
            ).toUtc().toIso8601String(),
            '2026-07-27T15:21:37.065Z',
            '2026-08-03T15:21:37.762Z',
            '2026-08-10T15:21:38.463Z',
          ].indexed)
            {
              'id': i + 1,
              'courseId': 21,
              'title': 'Day ${i + 1}',
              'type': 'regular',
              'status': 'completed',
              'liveStartedAt': at,
              'isUnlocked': true,
            },
        ]),
        5,
      );
    });

    // The same payload untouched: eight weekly classes, every one `completed`,
    // the last on 2026-08-10. Nothing is today and nothing is ahead, so the
    // screen opens on day 8.
    test('the live course-1 cohort opens on its final day', () async {
      const starts = [
        '2026-06-22T03:15:00.000Z',
        '2026-06-29T15:21:34.294Z',
        '2026-07-06T15:21:34.979Z',
        '2026-07-13T15:21:35.673Z',
        '2026-07-20T15:21:36.376Z',
        '2026-07-27T15:21:37.065Z',
        '2026-08-03T15:21:37.762Z',
        '2026-08-10T15:21:38.463Z',
      ];
      expect(
        await openedOn([
          for (final (i, at) in starts.indexed)
            {
              'id': i + 1,
              'courseId': 21,
              'title': 'Day ${i + 1}',
              'type': 'regular',
              'status': 'completed',
              'liveStartedAt': at,
              'isUnlocked': true,
            },
        ]),
        8,
      );
    });

    // Today's class is today's class even when it's locked: the strip opens
    // centred on it, and its hero is where the student finds the installment
    // that unlocks it — landing on last week's recording would hide that.
    test('a locked class dated today still opens', () async {
      final now = DateTime.now();
      final today = day(3, DateTime(now.year, now.month, now.day, 12))
        ..['isUnlocked'] = false;
      expect(
        await openedOn([
          day(1, now.subtract(const Duration(days: 14))),
          day(2, now.subtract(const Duration(days: 7))),
          today,
        ]),
        3,
      );
    });
  });

  // The `/modules` list can trim a slot card down to its title — the artwork,
  // layout and choices it renders live only on the single-module endpoint. So
  // opening one has to go and get them, exactly like picking a day does.
  test(
    "LearnCubit fetches a slot card's detail when the list trimmed it",
    () async {
      final service = _FakeLearnService();
      final cubit = LearnCubit(service);
      await cubit.load(19, courseTitle: 'Bootcamp');

      // Opens on a class, so only that class has gone to the network so far.
      expect(service.detailFetches, [16]);

      final offer = cubit.state.modules.firstWhere((m) => m.isOffer);
      expect(offer.type, ModuleType.offer);
      expect(offer.hasSlotContent, isFalse);
      expect(offer.description, isNull);

      cubit.selectModule(offer.id);
      await Future<void>.delayed(Duration.zero);

      expect(service.detailFetches, [16, 27]);
      final merged = cubit.state.selectedModule!;
      expect(merged.offerData?.layout, OfferLayout.choices);
      expect(merged.offerData?.pickableChoices.map((c) => c.label), [
        'Count me in',
        'Maybe later',
      ]);
      expect(merged.description, 'Sit in on the first two sessions, on us.');
      // The detail response says nothing about access, so the list's answer
      // stands — merging must never quietly unlock anything.
      expect(merged.isUnlocked, isTrue);
      expect(merged.type, ModuleType.offer);

      await cubit.close();
    },
  );

  // A payment card names no price, so the section has to find one. It buys the
  // next rung of the ladder — lowest `order` the student doesn't already own —
  // not merely the next one the API happened to list.
  test('LearnState picks the next unowned installment by order', () {
    CourseBundleModel bundle(int id, int order, {required bool owned}) =>
        CourseBundleModel.fromJson({
          'id': id,
          'courseId': 19,
          'title': 'Part $order',
          'price': '${order}000.00',
          'order': order,
          'moduleIds': [id],
          'isUnlocked': owned,
        });

    // Served out of order, with the paid-for rung in the middle.
    final state = LearnState(
      bundles: [
        bundle(3, 2, owned: false),
        bundle(1, 0, owned: true),
        bundle(2, 1, owned: false),
      ],
      modules: [
        CourseModuleModel.fromJson({'id': 1, 'title': 'a', 'isUnlocked': true}),
        CourseModuleModel.fromJson({
          'id': 2,
          'title': 'b',
          'isUnlocked': false,
        }),
        // A locked slot card is not a locked class — it must not make the
        // paid-up panel claim access is still landing.
        CourseModuleModel.fromJson({
          'id': 9,
          'title': 'ad',
          'type': 'ad',
          'isUnlocked': false,
        }),
      ],
    );
    expect(state.nextPayableBundle?.id, 2);
    expect(state.hasLockedClasses, isTrue);

    // Everything paid for: nothing to sell, so the section says so instead.
    final paid = LearnState(
      bundles: [bundle(1, 0, owned: true), bundle(2, 1, owned: true)],
      modules: [
        CourseModuleModel.fromJson({'id': 1, 'title': 'a', 'isUnlocked': true}),
      ],
    );
    expect(paid.nextPayableBundle, isNull);
    expect(paid.hasLockedClasses, isFalse);
  });

  test('ModuleType and OfferLayout parse the four slot types', () {
    expect(ModuleType.fromJson(null), ModuleType.regular);
    expect(ModuleType.fromJson('regular'), ModuleType.regular);
    expect(ModuleType.fromJson('offer'), ModuleType.offer);
    expect(ModuleType.fromJson('payment'), ModuleType.payment);
    expect(ModuleType.fromJson('notification'), ModuleType.notification);
    expect(ModuleType.fromJson('ad'), ModuleType.ad);
    // A type this build doesn't know is a card, not a class — guessing "class"
    // would mint a bogus day tab and fetch content that doesn't exist.
    expect(ModuleType.fromJson('webinar'), ModuleType.unknown);
    expect(ModuleType.unknown.isSlot, isTrue);
    expect(ModuleType.regular.isSlot, isFalse);
    // Only an offer can be answered.
    expect(ModuleType.offer.acceptsResponse, isTrue);
    expect(ModuleType.payment.acceptsResponse, isFalse);

    expect(OfferLayout.fromJson('cta'), OfferLayout.cta);
    expect(OfferLayout.fromJson('choices'), OfferLayout.choices);
    expect(OfferLayout.fromJson('info'), OfferLayout.info);
    expect(OfferLayout.fromJson(null), OfferLayout.unknown);

    // Day numbering runs around the cards, whatever type they are.
    final feed = [
      CourseModuleModel.fromJson({'id': 1, 'title': 'a'}),
      CourseModuleModel.fromJson({'id': 2, 'title': 'b', 'type': 'payment'}),
      CourseModuleModel.fromJson({'id': 3, 'title': 'c'}),
      CourseModuleModel.fromJson({
        'id': 4,
        'title': 'd',
        'type': 'notification',
      }),
    ];
    expect(moduleTabLabels(feed), ['D1', 'Payment', 'D2', 'Notice']);
  });

  test('ModuleOfferData reads a field only when its layout uses it', () {
    // The backend stores whatever it is sent, mixed layouts included — a card
    // must build against the fields its own layout renders.
    final mixed = ModuleOfferData.fromJson({
      'layout': 'cta',
      'ctaUrl': 'https://linkingdreams.com/refer',
      'choices': [
        {'id': 'b1e2', 'label': 'Yes, apply my 15% off', 'couponId': 7},
      ],
    });
    expect(mixed.ctaLink, 'https://linkingdreams.com/refer');
    expect(mixed.pickableChoices, isEmpty); // not a choices card
    expect(mixed.choices.single.couponId, 7);

    final poll = ModuleOfferData.fromJson({
      'layout': 'choices',
      'ctaUrl': 'https://example.com/ignored',
      'choices': [
        {'id': 'x', 'label': '19'},
        {'id': 'y', 'label': '20', 'description': 'best value'},
      ],
    });
    expect(poll.ctaLink, isNull); // not a cta card
    expect(poll.pickableChoices.length, 2);
    expect(poll.pickableChoices.last.description, 'best value');

    // An unset CTA arrives as "" as often as as null.
    expect(
      ModuleOfferData.fromJson({'layout': 'cta', 'ctaUrl': ''}).ctaLink,
      isNull,
    );
  });

  // A locked module of any kind is skipped: the single-module endpoint 403s
  // rather than degrading, so the request could only ever fail.
  test('LearnCubit skips the detail call for a locked module', () async {
    final service = _FakeLearnService();
    final cubit = LearnCubit(service);
    await cubit.load(19, courseTitle: 'Bootcamp');
    service.detailFetches.clear();

    cubit.selectModule(17); // locked day module
    await Future<void>.delayed(Duration.zero);

    expect(service.detailFetches, isEmpty);
    await cubit.close();
  });

  testWidgets('Course chat renders the thread, sender badges and composer', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(const ChatScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp')),
    );
    await tester.pump(); // kick off load()
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Course chat'), findsOneWidget);
    expect(find.text('Welcome everyone to the course!'), findsOneWidget);
    expect(find.text('Thanks, excited to get started!'), findsOneWidget);
    // Instructor message shows the author + role badge; mine has no header.
    expect(find.text('Piyush Garg'), findsOneWidget);
    expect(find.text('Instructor'), findsOneWidget);
    // The pinned composer is present.
    expect(find.text('Message…'), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Unmount so BlocProvider disposes the cubit and cancels its poll timer
    // (a pending periodic Timer would otherwise fail the test at teardown).
    await tester.pumpWidget(const SizedBox());
  });

  test('ChatCubit loads, sorts by id, and appends a sent message', () async {
    final cubit = ChatCubit(_FakeChatService());
    await cubit.load(19, currentUserId: 'u1');

    expect(cubit.state.status, ChatStatus.success);
    expect(cubit.state.messages.map((m) => m.id), [1, 2]);
    // The signed-in user's message is "mine"; the instructor's is not.
    expect(cubit.state.isMine(cubit.state.messages[1]), isTrue);
    expect(cubit.state.isMine(cubit.state.messages[0]), isFalse);
    expect(cubit.state.messages[0].isFromStaff, isTrue);

    final ok = await cubit.send('Great, see you all in class');
    expect(ok, isTrue);
    expect(cubit.state.messages.last.body, 'Great, see you all in class');
    expect(cubit.state.messages.map((m) => m.id), [1, 2, 3]);

    await cubit.close();
  });

  test('ChatCubit reply/edit composer modes are mutually exclusive', () async {
    final cubit = ChatCubit(_FakeChatService());
    await cubit.load(19, currentUserId: 'u1');
    final first = cubit.state.messages.first;

    cubit.startReply(first);
    expect(cubit.state.replyingTo?.id, first.id);
    expect(cubit.state.editing, isNull);

    // Switching to edit clears the reply target.
    cubit.startEdit(cubit.state.messages.last);
    expect(cubit.state.editing, isNotNull);
    expect(cubit.state.replyingTo, isNull);

    cubit.cancelComposerAction();
    expect(cubit.state.editing, isNull);
    expect(cubit.state.replyingTo, isNull);

    await cubit.close();
  });

  testWidgets('Course forum renders the thread list, filters and compose FAB', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(
      _host(
        const ForumScreen(courseId: 19, courseTitle: 'Full-Stack Bootcamp'),
      ),
    );
    await tester.pump(); // kick off load()
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Discussions'), findsWidgets);
    expect(find.text('How do I deploy a Flutter app?'), findsOneWidget);
    expect(find.text('Best state management for beginners?'), findsOneWidget);
    // Filter chips + compose affordance.
    expect(find.text('Questions'), findsOneWidget);
    expect(find.text('Ask'), findsOneWidget);
    // The answered question shows its badge.
    expect(find.text('Answered'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Forum thread renders the question, accepted answer and reply', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const ForumThreadScreen(threadId: 1)));
    await tester.pump(); // kick off load()
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('How do I deploy a Flutter app?'), findsOneWidget);
    expect(
      find.text('Run flutter build apk --release, then sign it.'),
      findsOneWidget,
    );
    expect(find.text('That worked, thank you!'), findsOneWidget);
    // The accepted answer is badged, and the reply box is present.
    expect(find.text('Answer'), findsWidgets);
    expect(find.text('Write a reply…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'ForumListCubit loads, votes optimistically and prepends new thread',
    () async {
      final cubit = ForumListCubit(_FakeForumService());
      await cubit.load(19, currentUserId: 'u1');
      expect(cubit.state.status, ForumListStatus.success);
      expect(cubit.state.threads.map((t) => t.id), [1, 2]);

      final q = cubit.state.threads.first;
      expect(cubit.state.isMine(q), isTrue); // authored by u1
      await cubit.toggleVote(q);
      final voted = cubit.state.threads.firstWhere((t) => t.id == q.id);
      expect(voted.hasVoted, isTrue);
      expect(voted.voteCount, q.voteCount + 1);

      final created = await cubit.createThread(
        type: ForumThreadType.discussion,
        title: 'New topic',
        body: 'Body',
      );
      expect(created, isNotNull);
      expect(cubit.state.threads.first.title, 'New topic');

      await cubit.close();
    },
  );

  test('ForumThreadCubit builds the reply tree and posts a reply', () async {
    final cubit = ForumThreadCubit(_FakeForumService());
    await cubit.load(1, currentUserId: 'u1');
    expect(cubit.state.status, ForumThreadStatus.success);

    // Accepted answer floats to the top; its child reply nests under it.
    expect(cubit.state.posts.length, 1);
    final answer = cubit.state.posts.first;
    expect(answer.isAnswer, isTrue);
    expect(answer.replies.single.id, 11);
    // The signed-in user is the thread author → may accept answers.
    expect(cubit.state.canAcceptAnswers, isTrue);

    final ok = await cubit.submitReply('One more question…');
    expect(ok, isTrue);
    // New top-level reply appended (id 50).
    expect(cubit.state.posts.any((p) => p.id == 50), isTrue);

    await cubit.close();
  });

  // ── Splash gate ─────────────────────────────────────────────────────────
  // Regression: the router parks on the splash screen until OnboardingGate
  // reports `loaded`, so the gate must resolve itself even when the store
  // never answers. A hang (not a throw) is the failure mode that stranded the
  // app before — so pump well past the deadline and assert it recovered.
  testWidgets('OnboardingGate unblocks the splash when storage hangs', (
    tester,
  ) async {
    final gate = OnboardingGate(_HangingOnboardingStore());
    expect(gate.loaded, isFalse);

    final loading = gate.load();
    await tester.pump(const Duration(seconds: 30));
    await loading;

    expect(
      gate.loaded,
      isTrue,
      reason: 'gate never loaded — the router would sit on splash forever',
    );
    // Falls back to "tour not seen": re-showing onboarding beats not launching.
    expect(gate.completed, isFalse);
  });

  // ── Enrollment history payload ──────────────────────────────────────────
  group('EnrollmentModel.fromJson', () {
    // The exact body `GET /enrollments/history` returns today.
    final historyItem = <String, dynamic>{
      'id': 51,
      'status': 'active',
      'accessType': 'full',
      'pricePaid': '249.99',
      'enrolledAt': '2026-08-02T14:24:55.527Z',
      'completedAt': null,
      'courseId': 19,
      'course': {
        'id': 19,
        'title': 'The Complete Full-Stack Web Development Bootcamp',
        'slug': 'complete-full-stack-web-development-bootcamp',
        'thumbnail': 'https://example.com/thumb.jpg',
        'teacher': {'id': 'jR4JL9s0', 'name': 'Nabin Dhami '},
      },
      'progress': {
        'totalModules': 11,
        'completedModules': 0,
        'progressPercent': 0,
        'unlockedModules': 11,
        'hasLockedModules': false,
      },
    };

    test('parses the object-shaped progress and new date keys', () {
      final e = EnrollmentModel.fromJson(historyItem);

      expect(e.id, 51);
      expect(e.courseId, 19);
      expect(e.pricePaid, '249.99');
      expect(e.status, EnrollmentStatus.active);
      expect(e.accessType, AccessType.full);
      // `enrolledAt` replaced `createdAt` — the old parser read the wrong key
      // and silently produced null here.
      expect(e.enrolledAt, DateTime.parse('2026-08-02T14:24:55.527Z'));
      expect(e.completedAt, isNull);

      expect(e.progress!.totalModules, 11);
      expect(e.progress!.completedModules, 0);
      expect(e.progress!.unlockedModules, 11);
      expect(e.progress!.hasLockedModules, isFalse);
      expect(e.progressFraction, 0);
      expect(e.isActive, isTrue);
      expect(e.isCompleted, isFalse);
    });

    test('keeps the trimmed course summary', () {
      final course = EnrollmentModel.fromJson(historyItem).course!;
      expect(course.id, 19);
      expect(course.title, startsWith('The Complete Full-Stack'));
      // The API sends a trailing space; TeacherModel trims it.
      expect(course.teacher?.name, 'Nabin Dhami');
      // Fields the summary omits fall back rather than throwing.
      expect(course.description, isEmpty);
      expect(course.avgRating, isNull);
    });

    test('progressPercent drives the 0–1 fraction the bars use', () {
      final e = EnrollmentModel.fromJson({
        ...historyItem,
        'progress': {...historyItem['progress']! as Map, 'progressPercent': 45},
      });
      expect(e.progressFraction, closeTo(0.45, 1e-9));
    });

    test('completed enrollments read as completed', () {
      final e = EnrollmentModel.fromJson({
        ...historyItem,
        'status': 'completed',
        'completedAt': '2026-08-03T10:00:00.000Z',
        'progress': {
          ...historyItem['progress']! as Map,
          'completedModules': 11,
          'progressPercent': 100,
        },
      });
      expect(e.isCompleted, isTrue);
      expect(e.isActive, isFalse);
      expect(e.progressFraction, 1.0);
      expect(e.completedAt, isNotNull);
    });

    // `GET /enrollments/:id` may still send a bare number.
    test('still accepts a scalar progress', () {
      expect(
        EnrollmentModel.fromJson({
          ...historyItem,
          'progress': 0.6,
        }).progressFraction,
        closeTo(0.6, 1e-9),
      );
      expect(
        EnrollmentModel.fromJson({
          ...historyItem,
          'progress': 60,
        }).progressFraction,
        closeTo(0.6, 1e-9),
      );
    });

    test('survives a missing progress object and course', () {
      final e = EnrollmentModel.fromJson({'id': 7, 'courseId': 3});
      expect(e.progress, isNull);
      expect(e.progressFraction, 0);
      expect(e.course, isNull);
      expect(e.courseId, 3);
      expect(e.status, EnrollmentStatus.unknown);
    });
  });

  // ── The today heartbeat ─────────────────────────────────────────────────
  group('SoftPulse', () {
    // No MaterialApp: its route transitions bring FadeTransitions of their own.
    Widget host(Widget child, {bool reduceMotion = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Directionality(textDirection: TextDirection.ltr, child: child),
    );

    double opacityOf(WidgetTester tester) => tester
        .widget<FadeTransition>(find.byType(FadeTransition))
        .opacity
        .value;

    testWidgets('fades the child in and out', (tester) async {
      // Timings passed explicitly so the test pins the behaviour, not whatever
      // the defaults are tuned to this week.
      await tester.pumpWidget(
        host(
          const SoftPulse(
            minOpacity: 0.4,
            period: Duration(milliseconds: 1000),
            child: Text('Today'),
          ),
        ),
      );
      await tester.pump();
      final bright = opacityOf(tester);

      // A full leg in, it sits at its dimmest — measurably down, but never
      // off, or the label it marks would flicker out of readability.
      await tester.pump(const Duration(milliseconds: 1000));
      final dim = opacityOf(tester);
      expect(dim, lessThan(bright));
      expect(dim, closeTo(0.4, 0.01));

      // …and climbs back on the return leg, so it pulses rather than snapping.
      await tester.pump(const Duration(milliseconds: 500));
      expect(opacityOf(tester), greaterThan(dim));
    });

    testWidgets('never fades far enough to hide its label', (tester) async {
      await tester.pumpWidget(host(const SoftPulse(child: Text('Today'))));
      await tester.pump();

      // Sampled across a couple of full cycles at the shipped defaults: the
      // badge blinks hard, but the word underneath stays readable throughout.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        expect(opacityOf(tester), greaterThanOrEqualTo(0.2));
      }
    });

    testWidgets('holds still under reduce motion', (tester) async {
      await tester.pumpWidget(
        host(const SoftPulse(child: Text('Today')), reduceMotion: true),
      );
      await tester.pump(const Duration(milliseconds: 550));

      expect(find.byType(FadeTransition), findsNothing);
      expect(find.text('Today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ── Recordings that can't be embedded ───────────────────────────────────
  // Only YouTube plays inline. A Drive link (or anything else an instructor
  // pastes in) has to degrade to a poster that hands the URL to the browser —
  // never a dead black box, and never an embed that silently fails to load.
  group('LearnPlayer with a non-YouTube recording', () {
    testWidgets('offers to open a Drive recording externally', (tester) async {
      _usePhoneViewport(tester);
      await tester.pumpWidget(
        _host(
          const Scaffold(
            body: LearnPlayer(
              videoUrl: 'https://drive.google.com/file/d/abc123/view',
              placeholder: Text('NOTHING TO PLAY'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Watch on Google Drive'), findsOneWidget);
      expect(find.text('Opens outside the app'), findsOneWidget);
      expect(find.text('NOTHING TO PLAY'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('falls back to the placeholder with no URL', (tester) async {
      _usePhoneViewport(tester);
      await tester.pumpWidget(
        _host(
          const Scaffold(
            body: LearnPlayer(
              videoUrl: null,
              placeholder: Text('NOTHING TO PLAY'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('NOTHING TO PLAY'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ── Backing out of the app ──────────────────────────────────────────────
  // A tab root has nothing to pop, so a back press there would close the app.
  // It's the easiest gesture on the phone to fire by accident, so it asks
  // first — and on another tab it walks back to Home instead.
  group('back press out of the tab shell', () {
    late List<MethodCall> platformCalls;

    setUp(() {
      ExitConfirmation.reset();
      platformCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            platformCalls.add(call);
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      ExitConfirmation.reset();
    });

    bool closed() =>
        platformCalls.any((c) => c.method == 'SystemNavigator.pop');

    /// What the framework last told Android about who owns the back gesture.
    /// Null when it never said.
    bool? handlesBack() => platformCalls
        .where((c) => c.method == 'SystemNavigator.setFrameworkHandlesBack')
        .map((c) => c.arguments as bool)
        .lastOrNull;

    /// The shape of the real app: two branch tabs, each a
    /// [BaseScaffoldWrapper], under one shell page. [shellHandlesBack] mirrors
    /// the `PopScope` that `MainNavigationScreen` puts on the shell.
    GoRouter buildRouter({bool shellHandlesBack = true}) => GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) {
            final scaffold = Scaffold(body: shell);
            return shellHandlesBack
                ? PopScope(
                    canPop: false,
                    onPopInvokedWithResult: (didPop, _) {
                      if (didPop) return;
                      ExitConfirmation.handleBack(context);
                    },
                    child: scaffold,
                  )
                : scaffold;
          },
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (_, _) =>
                      const BaseScaffoldWrapper(body: Text('Home tab')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/explore',
                  builder: (_, _) =>
                      const BaseScaffoldWrapper(body: Text('Explore tab')),
                ),
              ],
            ),
          ],
        ),
      ],
    );

    Future<void> pumpShell(WidgetTester tester, GoRouter router) async {
      _usePhoneViewport(tester);
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (context, _) => MaterialApp.router(
            theme: lightTheme(context),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      // The report to the platform only goes out with the app resumed, and
      // only when the history changes — so visit the other tab and come back.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      router.go('/explore');
      await tester.pump(const Duration(milliseconds: 400));
      router.go('/home');
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> pressBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pump();
    }

    // Android decides who gets the back gesture by asking the *root*
    // navigator's top route — the shell. The tab screens' own handling sits a
    // navigator deeper, where the platform can't see it, so without a PopScope
    // on the shell the framework answers "not mine" and Android (predictive
    // back, on by default from targetSdk 35) closes the app without ever
    // asking Flutter. These two pin that contract from both sides.
    testWidgets('the shell claims the back gesture for Flutter', (
      tester,
    ) async {
      await pumpShell(tester, buildRouter());
      expect(handlesBack(), isTrue);
    });

    testWidgets('without it the platform is told the opposite', (tester) async {
      await pumpShell(tester, buildRouter(shellHandlesBack: false));
      expect(handlesBack(), isFalse);
    });

    testWidgets('back on another tab returns to Home', (tester) async {
      final router = buildRouter();
      await pumpShell(tester, router);
      router.go('/explore');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Explore tab'), findsOneWidget);

      await pressBack(tester);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Home tab'), findsOneWidget);
      expect(find.text('Press back again to exit'), findsNothing);
      expect(closed(), isFalse);
    });

    testWidgets('back on Home warns first, then leaves on the second press', (
      tester,
    ) async {
      await pumpShell(tester, buildRouter());

      await pressBack(tester);
      expect(find.text('Press back again to exit'), findsOneWidget);
      expect(closed(), isFalse);

      await pressBack(tester);
      expect(closed(), isTrue);
    });

    testWidgets('a fresh gesture asks again rather than exiting', (
      tester,
    ) async {
      await pumpShell(tester, buildRouter());

      await pressBack(tester);
      expect(closed(), isFalse);

      // The offer expired between presses.
      ExitConfirmation.reset();
      await pressBack(tester);
      expect(closed(), isFalse);
      expect(find.text('Press back again to exit'), findsOneWidget);
    });
  });

  // ── Course cards fit their containers ───────────────────────────────────
  // Every card carries the recurring class window, and the rails that hold
  // them are fixed-height — so a card grown by one more row overflows silently
  // in release builds. These pin each card's tallest realistic shape (two-line
  // title, teacher, schedule, rating, discounted price, Bestseller badge)
  // inside the exact box the app gives it.
  group('course cards with a class schedule', () {
    final course = CourseModel.fromJson({
      ..._courseJson(
        90,
        'The Complete Full-Stack Web Development Bootcamp for Beginners',
      ),
      'startHour': '06:00',
      'endHour': '08:00',
      // The cards pair the daily window with the course's overall length, so
      // the fixture carries both — that pair is the tallest the meta row gets.
      'durationValue': 8,
      'durationUnit': 'weeks',
    });

    Future<void> pumpCard(
      WidgetTester tester,
      Widget card, {
      required double width,
      required double height,
    }) async {
      _usePhoneViewport(tester);
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: Center(
              child: SizedBox(width: width, height: height, child: card),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('the rail card fits its 316px rail', (tester) async {
      await pumpCard(
        tester,
        CourseCard(course: course),
        width: 172,
        height: 316,
      );
      expect(find.text('6:00 AM - 8:00 AM'), findsOneWidget);
      expect(find.text('8 weeks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the featured card fits its 348px rail', (tester) async {
      await pumpCard(
        tester,
        FeaturedCourseCard(course: course),
        width: 300,
        height: 348,
      );
      expect(find.text('6:00 AM - 8:00 AM'), findsOneWidget);
      expect(find.text('8 weeks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the wishlist tile fits its grid cell', (tester) async {
      // The 2-up grid at 375 wide: (375 - 32 padding - 16 gutter) / 2, sized by
      // the screen's childAspectRatio.
      const cellWidth = (375 - 32 - AppConstants.spacingMd) / 2;
      await pumpCard(
        tester,
        // The tile embeds a wishlist heart, which reads the cubit.
        BlocProvider<WishlistCubit>.value(
          value: locator<WishlistCubit>(),
          child: WishlistCourseCard(course: course),
        ),
        width: cellWidth,
        height: cellWidth / 0.60,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the list tile lays out at full width', (tester) async {
      await pumpCard(
        tester,
        CourseListTile(course: course),
        width: 375 - 32,
        height: 200,
      );
      expect(find.text('6:00 AM - 8:00 AM'), findsOneWidget);
      expect(find.text('8 weeks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ── Course length ───────────────────────────────────────────────────────
  // How long the course runs comes from either an explicit value/unit pair or
  // the cohort's start/end dates; the card shows one plain-language label and
  // hides the row when neither is readable.
  group('CourseModel.durationLabel', () {
    String? labelFor(Map<String, Object?> extra) => CourseModel.fromJson({
      ..._courseJson(1, 'Course'),
      ...extra,
    }).durationLabel;

    test('prefers the explicit value/unit the instructor advertised', () {
      expect(
        labelFor({'durationValue': 2, 'durationUnit': 'weeks'}),
        '2 weeks',
      );
      expect(labelFor({'durationValue': 10, 'durationUnit': 'day'}), '10 days');
      expect(
        labelFor({'durationValue': 1, 'durationUnit': 'months'}),
        '1 month',
      );
      expect(
        labelFor({'durationValue': '6', 'durationUnit': 'WEEKS'}),
        '6 weeks',
      );
    });

    test('hours read as working hours', () {
      expect(
        labelFor({'durationValue': 40, 'durationUnit': 'hours'}),
        '40 working hours',
      );
      expect(
        labelFor({'durationValue': 1, 'durationUnit': 'hour'}),
        '1 working hour',
      );
    });

    test('falls back to the span between the cohort dates', () {
      expect(
        labelFor({
          'startTime': '2026-06-01T00:00:00Z',
          'endTime': '2026-06-11T00:00:00Z',
        }),
        '10 days',
      );
      expect(
        labelFor({
          'startTime': '2026-06-01T00:00:00Z',
          'endTime': '2026-07-27T00:00:00Z',
        }),
        '8 weeks',
      );
      expect(
        labelFor({
          'startTime': '2026-01-01T00:00:00Z',
          'endTime': '2026-04-01T00:00:00Z',
        }),
        '3 months',
      );
    });

    test('ignores a unit it cannot spell and uses the dates instead', () {
      expect(
        labelFor({
          'durationValue': 4,
          'durationUnit': 'sessions',
          'startTime': '2026-06-01T00:00:00Z',
          'endTime': '2026-06-08T00:00:00Z',
        }),
        '7 days',
      );
    });

    test('hides itself when there is nothing to measure', () {
      expect(labelFor({}), isNull);
      expect(labelFor({'durationValue': 0, 'durationUnit': 'weeks'}), isNull);
      expect(labelFor({'durationUnit': 'weeks'}), isNull);
      expect(
        labelFor({
          'startTime': '2026-06-10T00:00:00Z',
          'endTime': '2026-06-01T00:00:00Z',
        }),
        isNull,
      );
    });
  });

  // ── Class-window parsing ────────────────────────────────────────────────
  // `startHour` / `endHour` arrive in whatever shape the backend feels like
  // sending; the cards only ever show a clean 12-hour label, and hide the row
  // entirely rather than printing junk.
  group('CourseModel.classTimeLabel', () {
    String? labelFor(Object? start, Object? end) => CourseModel.fromJson({
      ..._courseJson(1, 'Course'),
      'startHour': start,
      'endHour': end,
    }).classTimeLabel;

    test('formats a 24-hour window as a 12-hour range', () {
      expect(labelFor('06:00', '08:30'), '6:00 AM - 8:30 AM');
      expect(labelFor('13:05', '15:00'), '1:05 PM - 3:00 PM');
      expect(labelFor('00:00', '12:00'), '12:00 AM - 12:00 PM');
    });

    test('accepts seconds, bare hours and am/pm spellings', () {
      expect(labelFor('18:00:00', 18), '6:00 PM - 6:00 PM');
      expect(labelFor('6:00 PM', '7 pm'), '6:00 PM - 7:00 PM');
      expect(labelFor('12:15 am', null), '12:15 AM');
    });

    test('falls back to whichever end of the window is present', () {
      expect(labelFor(null, '08:00'), '8:00 AM');
      expect(labelFor('08:00', null), '8:00 AM');
    });

    test('hides itself for missing or unusable values', () {
      expect(labelFor(null, null), isNull);
      expect(labelFor('', '   '), isNull);
      expect(labelFor('soon', '25:00'), isNull);
    });
  });

  // ── Short description ───────────────────────────────────────────────────
  // The line under the course title. The backend has no agreed key for it yet
  // (`GET /courses/:id/preview` documents only `description`), so the parser
  // takes whichever alias turns up — and ignores blank ones.
  group('CourseModel.subtitle', () {
    String? subtitleFor(Map<String, Object?> extra) =>
        CourseModel.fromJson({..._courseJson(1, 'Course'), ...extra}).subtitle;

    test('accepts every alias, camelCase or snake_case', () {
      expect(subtitleFor({'subtitle': 'Ship real apps'}), 'Ship real apps');
      expect(subtitleFor({'sub_title': 'Ship real apps'}), 'Ship real apps');
      expect(
        subtitleFor({'shortDescription': 'Ship real apps'}),
        'Ship real apps',
      );
      expect(
        subtitleFor({'short_description': 'Ship real apps'}),
        'Ship real apps',
      );
      expect(subtitleFor({'headline': 'Ship real apps'}), 'Ship real apps');
      expect(subtitleFor({'tagline': 'Ship real apps'}), 'Ship real apps');
    });

    test('a blank alias does not shadow a populated one', () {
      // `??` chaining got this wrong: `""` is not null, so it won.
      expect(
        subtitleFor({'subtitle': '   ', 'short_description': 'The real one'}),
        'The real one',
      );
    });

    test('hides itself when the backend sends none of them', () {
      expect(subtitleFor({}), isNull);
      expect(subtitleFor({'subtitle': '', 'headline': '  '}), isNull);
    });
  });

  // ── Delivery mode & cohort dates ────────────────────────────────────────
  // `type` and the start/end dates reach the detail page's meta list. Both
  // hide themselves when the backend leaves them out, which it often does.
  group('CourseModel.typeLabel', () {
    String? labelFor(Object? type) => CourseModel.fromJson({
      ..._courseJson(1, 'Course'),
      'type': type,
    }).typeLabel;

    test('names each delivery mode', () {
      expect(labelFor('online'), 'Online course');
      expect(labelFor('offline'), 'In-person course');
      expect(labelFor('private'), 'Private course');
    });

    test('hides itself rather than printing "Unknown"', () {
      expect(labelFor(null), isNull);
      expect(labelFor('hybrid'), isNull);
    });
  });

  group('CourseModel.dateRangeLabel', () {
    // No `Z`: parsed as local time, so the rendered day is the same in every
    // timezone a test machine might sit in.
    String? labelFor({String? start, String? end}) => CourseModel.fromJson({
      ..._courseJson(1, 'Course'),
      'startTime': start,
      'endTime': end,
    }).dateRangeLabel;

    test('drops the repeated year within a single year', () {
      expect(
        labelFor(start: '2026-01-12T06:00:00', end: '2026-03-09T08:00:00'),
        '12 Jan - 9 Mar 2026',
      );
    });

    test('spells both years when the cohort crosses one', () {
      expect(
        labelFor(start: '2026-11-02T06:00:00', end: '2027-01-18T08:00:00'),
        '2 Nov 2026 - 18 Jan 2027',
      );
    });

    test('degrades to one end when only one was sent', () {
      expect(labelFor(start: '2026-01-12T06:00:00'), 'Starts 12 Jan 2026');
      expect(labelFor(end: '2026-03-09T08:00:00'), 'Ends 9 Mar 2026');
    });

    test('hides itself when neither end is known', () {
      expect(labelFor(), isNull);
    });
  });

  // ── Empty/error states stay pullable ────────────────────────────────────
  // A short, centred empty state is not scrollable, so it swallows the drag and
  // the surrounding RefreshIndicator never fires. ScrollableStateBody exists to
  // keep the gesture alive; this proves it does, and that a plain Center does
  // not (the behaviour every empty/error view had before).
  group('ScrollableStateBody', () {
    Widget host(Widget child, {required VoidCallback onRefresh}) => MaterialApp(
      home: Scaffold(
        body: RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: child,
        ),
      ),
    );

    testWidgets('keeps a tiny child pullable', (tester) async {
      _usePhoneViewport(tester);
      var refreshed = 0;
      await tester.pumpWidget(
        host(
          const ScrollableStateBody(child: Text('Nothing here')),
          onRefresh: () => refreshed++,
        ),
      );
      await tester.pump();

      await tester.fling(find.text('Nothing here'), const Offset(0, 320), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(refreshed, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a bare Center swallows the same pull', (tester) async {
      _usePhoneViewport(tester);
      var refreshed = 0;
      await tester.pumpWidget(
        host(
          const Center(child: Text('Nothing here')),
          onRefresh: () => refreshed++,
        ),
      );
      await tester.pump();

      await tester.fling(find.text('Nothing here'), const Offset(0, 320), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(refreshed, 0, reason: 'baseline: this is what was broken');
    });

    testWidgets('falls back to Center when height is unbounded', (
      tester,
    ) async {
      _usePhoneViewport(tester);
      // Nested in a scrollable — no viewport to fill, and an infinite
      // constraint would throw if it tried to build its own.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: const [
                ScrollableStateBody(child: Text('Nested empty')),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Nested empty'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ── Router redirect matrix ──────────────────────────────────────────────
  // The launch decision, exercised directly. Two regressions lived here.
  group('AppRouter.resolveRedirect', () {
    String? at(
      String location, {
      bool onboardingLoaded = true,
      bool onboardingCompleted = true,
      bool isGuest = false,
      bool hasToken = false,
      bool preferencesPending = false,
      // The normal case is a cubit that agrees with storage, so these default
      // to "resolved, and authenticated iff a token exists". The tests that
      // matter here are the ones that pass them apart deliberately.
      bool sessionResolved = true,
      bool? isAuthenticated,
    }) => AppRouter.resolveRedirect(
      location: location,
      onboardingLoaded: onboardingLoaded,
      onboardingCompleted: onboardingCompleted,
      isGuest: isGuest,
      isAuthenticated: isAuthenticated ?? hasToken,
      sessionResolved: sessionResolved,
      hasToken: hasToken,
      preferencesPending: preferencesPending,
    );

    test('holds on splash until the onboarding flag is read', () {
      expect(at(AppRoutes.splashPath, onboardingLoaded: false), isNull);
      expect(
        at(AppRoutes.homePath, onboardingLoaded: false),
        AppRoutes.splashPath,
      );
    });

    test('first run sends a signed-out user to the tour', () {
      expect(
        at(AppRoutes.splashPath, onboardingCompleted: false),
        AppRoutes.onboardingPath,
      );
      expect(at(AppRoutes.onboardingPath, onboardingCompleted: false), isNull);
    });

    // Regression: this returned null, leaving a returning signed-out user
    // parked on the splash screen with nothing to move them along.
    test('returning signed-out user leaves splash for login', () {
      expect(at(AppRoutes.splashPath), AppRoutes.loginPath);
      expect(at(AppRoutes.onboardingPath), AppRoutes.loginPath);
    });

    // Regression: every auth-flow route bounced straight back to login, so
    // Sign up / Forgot password / OTP / Reset password were unreachable.
    test('signed-out user may move freely inside the auth flow', () {
      expect(at(AppRoutes.loginPath), isNull);
      expect(at(AppRoutes.signupPath), isNull);
      expect(at(AppRoutes.forgotPasswordPath), isNull);
      expect(at(AppRoutes.otpVerificationPath), isNull);
      expect(at(AppRoutes.resetPasswordPath), isNull);
    });

    test('a live session skips splash, tour and the whole auth flow', () {
      for (final path in [
        AppRoutes.splashPath,
        AppRoutes.onboardingPath,
        ...AppRoutes.authFlowPaths,
      ]) {
        expect(at(path, hasToken: true), AppRoutes.homePath, reason: path);
      }
      expect(at(AppRoutes.wishlistPath, hasToken: true), isNull);
    });

    test('a fresh sign-up is routed through preferences once', () {
      expect(
        at(AppRoutes.homePath, hasToken: true, preferencesPending: true),
        '${AppRoutes.preferencesPath}?onboarding=true',
      );
      // Already there — don't redirect onto itself and trip a loop.
      expect(
        at(AppRoutes.preferencesPath, hasToken: true, preferencesPending: true),
        isNull,
      );
    });

    test('guests browse everything but splash and the tour', () {
      expect(at(AppRoutes.splashPath, isGuest: true), AppRoutes.homePath);
      expect(at(AppRoutes.onboardingPath, isGuest: true), AppRoutes.homePath);
      expect(at(AppRoutes.homePath, isGuest: true), isNull);
      expect(at(AppRoutes.loginPath, isGuest: true), isNull);
    });

    // Regression: this returned null, so signing out of the Profile tab (or a
    // 401 killing the session mid-screen) left the user parked inside the tab
    // shell, signed out, looking at a login gate the guard never moved past.
    test('a signed-out user is pulled out of the app back to login', () {
      for (final path in [
        AppRoutes.profilePath,
        AppRoutes.myLearningPath,
        AppRoutes.wishlistPath,
        AppRoutes.homePath,
      ]) {
        expect(at(path), AppRoutes.loginPath, reason: path);
      }
    });

    // Regression, and the one the user actually hit: a token left on disk that
    // the cubit has already rejected. Every screen gates on the cubit, so the
    // tabs correctly showed the "Log in" gate — but the guard gated app access
    // on the token, so /login (an auth-flow path) redirected straight back to
    // /home. Tapping Log in could never reach the login screen; it just
    // reloaded the dashboard.
    test('a rejected session is not resurrected by a token left on disk', () {
      String? stale(String path) =>
          at(path, hasToken: true, isAuthenticated: false);

      expect(stale(AppRoutes.loginPath), isNull);
      expect(stale(AppRoutes.signupPath), isNull);
      expect(stale(AppRoutes.forgotPasswordPath), isNull);
      // ...and the tabs it was showing the gate on send them to login.
      expect(stale(AppRoutes.profilePath), AppRoutes.loginPath);
      expect(stale(AppRoutes.wishlistPath), AppRoutes.loginPath);
      expect(stale(AppRoutes.myLearningPath), AppRoutes.loginPath);
      // A stale token must not drag them through the preferences prompt either.
      expect(
        at(
          AppRoutes.loginPath,
          hasToken: true,
          isAuthenticated: false,
          preferencesPending: true,
        ),
        isNull,
      );
    });

    // The flip side: while the cubit is still resolving (status `unknown` on
    // the launch path) the token IS the only signal, and must still be used —
    // otherwise a returning user gets a flash of the login screen.
    test('an unresolved session still trusts the stored token at launch', () {
      expect(
        at(
          AppRoutes.splashPath,
          hasToken: true,
          isAuthenticated: false,
          sessionResolved: false,
        ),
        AppRoutes.homePath,
      );
      expect(
        at(
          AppRoutes.splashPath,
          hasToken: false,
          isAuthenticated: false,
          sessionResolved: false,
        ),
        AppRoutes.loginPath,
      );
    });

    test('the browser and video player are reachable in every auth state', () {
      for (final guest in [true, false]) {
        expect(at(AppRoutes.webViewPath, isGuest: guest), isNull);
        expect(at(AppRoutes.videoPlayerPath, isGuest: guest), isNull);
      }
    });
  });

  // ── Responsive layouts ──────────────────────────────────────────────────────
  // Every top-level screen, at every device class the app ships to, at the
  // normal and the largest text scale the app draws. The only assertion is
  // "nothing overflowed": a RenderFlex overflow is reported as a test
  // exception, so any card, rail or row that doesn't fit a 320-wide phone or
  // a tablet shows up here before it shows up on a device.
  group('responsive layouts', () {
    const viewports = <({String name, Size size})>[
      (name: 'small phone', size: Size(320, 568)),
      (name: 'android phone', size: Size(360, 780)),
      (name: 'iphone', size: Size(375, 812)),
      (name: 'large phone', size: Size(430, 932)),
      (name: 'phone landscape', size: Size(844, 390)),
      (name: 'tablet portrait', size: Size(768, 1024)),
      (name: 'tablet landscape', size: Size(1024, 768)),
    ];
    const textScales = [1.0, 1.3];

    Widget withProfile(Widget child) => BlocProvider<ProfileCubit>.value(
      value: locator<ProfileCubit>()..ensureLoaded(),
      child: child,
    );
    Widget withHome(Widget child) => MultiBlocProvider(
      providers: [
        BlocProvider<HomeCubit>.value(
          value: locator<HomeCubit>()..ensureLoaded(),
        ),
        BlocProvider<AdvertisementCubit>.value(
          value: locator<AdvertisementCubit>()..ensureLoaded(),
        ),
      ],
      child: child,
    );

    final screens = <({String name, Widget Function() build})>[
      (name: 'Home', build: () => withHome(const HomeScreen())),
      (
        name: 'Course detail',
        build: () => const CourseDetailScreen(courseId: 1),
      ),
      (
        name: 'Course detail (free trial)',
        build: () => const CourseDetailScreen(courseId: 3),
      ),
      (
        name: 'Learn',
        build: () => const LearnScreen(courseId: 19, courseTitle: 'Bootcamp'),
      ),
      (name: 'My Learning', build: () => const MyLearningScreen()),
      (name: 'Wishlist', build: () => const WishlistScreen()),
      (name: 'Profile', build: () => const ProfileScreen()),
      (
        name: 'Edit profile',
        build: () => withProfile(const EditProfileScreen()),
      ),
      (name: 'Help & support', build: () => const HelpSupportScreen()),
      (name: 'Certificates', build: () => const CertificatesScreen()),
      (
        name: 'Transaction detail',
        build: () => const TransactionDetailScreen(courseId: 22),
      ),
      (
        name: 'Instructor profile',
        build: () => const InstructorProfileScreen(instructorId: 'ins_1'),
      ),
    ];

    for (final vp in viewports) {
      for (final scale in textScales) {
        for (final screen in screens) {
          testWidgets('${screen.name} fits ${vp.name} @${scale}x', (
            tester,
          ) async {
            tester.view.physicalSize = vp.size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);
            _signIn();
            locator<WishlistCubit>().ensureLoaded();
            await tester.pumpWidget(_host(screen.build(), textScale: scale));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
            // Scroll to the end too — a rail or row below the fold overflows
            // just as badly as one above it.
            final scrollable = find.byType(Scrollable);
            if (scrollable.evaluate().isNotEmpty) {
              await tester.drag(scrollable.first, const Offset(0, -4000));
              await tester.pump(const Duration(milliseconds: 500));
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('the checkout sheet fits a small phone at 1.3x', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _signIn();
      await tester.pumpWidget(
        _host(const CourseDetailScreen(courseId: 3), textScale: 1.3),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Enroll for free'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Checkout'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the assignment sheet fits a small phone at 1.3x', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: AssignmentSubmitSheet(
              assignment: ModuleAssignmentModel.fromJson({
                'id': 4,
                'title': 'Build a responsive landing page with Flexbox',
              }),
              initialNotes: 'My notes',
              initialLinks: const ['https://github.com/me/repo'],
              onSubmit: (_) async => true,
            ),
          ),
          textScale: 1.3,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
  });

  // ── The Home showcase: interests, rails, and the admin's labels ───────────
  // Everything below was reported broken from the live app: the interests the
  // student picked weren't on Home, the feed ignored them, changing category
  // changed nothing, and the Bestseller/Hot & New/Value for money labels were
  // missing. The suite had no coverage here at all — its fake answered
  // `fetchShowcase` with `ShowcaseModel.legacy`, which has no `topRated` rail
  // and no `interests[]`, so the real payload shape was never built.

  test('CourseModel reads the admin label vocabulary', () {
    CourseModel parse(Map<String, dynamic> extra) =>
        CourseModel.fromJson(_courseJson(1, 'Course')..addAll(extra));

    // The live `PTE Academic` row: featured, and pinned to value_for_money.
    // This is the case that printed "Bestseller" on it.
    expect(
      parse({
        'labels': ['value_for_money'],
        'labelOverride': 'value_for_money',
        'isValueForMoney': true,
      }).primaryLabel,
      CourseLabel.valueForMoney,
    );
    // All three at once (live course 3), ranked by how hard each one sells
    // rather than by the order the backend serialised them in.
    expect(
      parse({
        'labels': ['value_for_money', 'hot_new', 'best_seller'],
      }).displayLabels,
      [CourseLabel.bestSeller, CourseLabel.hotNew, CourseLabel.valueForMoney],
    );
    // An override leads and doesn't repeat itself out of `labels`.
    expect(
      parse({
        'labels': ['best_seller', 'hot_new'],
        'labelOverride': 'hot_new',
      }).displayLabels,
      [CourseLabel.hotNew, CourseLabel.bestSeller],
    );
    // Spellings the admin panel writes, and the one it might write next.
    expect(
      parse({
        'labels': ['hotNew'],
      }).primaryLabel,
      CourseLabel.hotNew,
    );
    expect(
      parse({
        'labels': ['Best Seller'],
      }).primaryLabel,
      CourseLabel.bestSeller,
    );
    // The standalone boolean that ships beside the token adds a label of its
    // own, so a payload carrying only that still gets a badge.
    expect(parse({'isValueForMoney': true}).displayLabels, [
      CourseLabel.valueForMoney,
    ]);
    // A token this app can't spell is dropped (and logged), never printed raw.
    expect(
      parse({
        'labels': ['sponsored'],
      }).displayLabels,
      isEmpty,
    );
    // `labels: []` is the admin saying "unlabelled" — the pre-label
    // `isFeatured` fallback must not overrule that. `_courseJson` is featured.
    expect(parse({'labels': <String>[]}).displayLabels, isEmpty);
    // A payload that never mentions labels keeps the old behaviour, so this
    // doesn't blank every badge on a backend that hasn't shipped them yet.
    expect(parse(const {}).primaryLabel, CourseLabel.bestSeller);
    expect(parse({'isFeatured': false}).displayLabels, isEmpty);
  });

  testWidgets('a card wears the label the admin set, not "Bestseller"', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final pinned = CourseModel.fromJson(
      _courseJson(31, 'PTE Academic')..addAll({
        'isFeatured': true,
        'labels': ['value_for_money'],
        'labelOverride': 'value_for_money',
      }),
    );
    await tester.pumpWidget(_host(Scaffold(body: CourseCard(course: pinned))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Value for money'), findsOneWidget);
    expect(
      find.text('Bestseller'),
      findsNothing,
      reason:
          'the badge was hardcoded and gated on isFeatured, so the one '
          'course the admin had labelled "Value for money" was the one '
          'course that said "Bestseller"',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a best_seller course that is not featured still gets a badge', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final course = CourseModel.fromJson(
      _courseJson(32, 'Finland Entrance Preparation')..addAll({
        'isFeatured': false,
        'labels': ['best_seller', 'hot_new'],
      }),
    );
    await tester.pumpWidget(_host(Scaffold(body: CourseCard(course: course))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Gated on isFeatured, the two live best_seller courses wore nothing.
    expect(find.text('Bestseller'), findsOneWidget);
    // One pill per card: the card's height is the rail's height, so a second
    // row of badges would push the price out of every rail on Home.
    expect(find.text('Hot & New'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the detail page shows every label a course carries', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final course = CourseModel.fromJson(
      _courseJson(33, 'Entrance Preparation')..addAll({
        'labels': ['best_seller', 'hot_new', 'value_for_money'],
      }),
    );
    await tester.pumpWidget(
      _host(Scaffold(body: CourseLabelBadges(course: course))),
    );
    await tester.pump();

    expect(find.text('Bestseller'), findsOneWidget);
    expect(find.text('Hot & New'), findsOneWidget);
    expect(find.text('Value for money'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('showcase interests survive every shape the backend might send', () {
    const categories = [
      CategoryModel(id: 6, slug: 'pte', title: 'PTE'),
      CategoryModel(id: 3, slug: 'test-preparation', title: 'Test Preparation'),
    ];
    List<String> titles(Object? interests) => ShowcaseModel.fromJson({
      'interests': interests,
      'rails': const <dynamic>[],
    }).resolvedInterests(categories).map((c) => c.title).toList();

    expect(
      titles([
        {'id': 6, 'slug': 'pte', 'title': 'PTE'},
      ]),
      ['PTE'],
    );
    expect(
      titles([
        {
          'category': {'id': 3, 'title': 'Test Preparation'},
        },
      ]),
      ['Test Preparation'],
    );
    // Bare ids — the shape `PUT /students/me/preferences` itself uses. These
    // used to be dropped on the floor, which looked exactly like "this
    // student has no interests" with nothing in the payload to blame.
    expect(titles([6, 3]), ['PTE', 'Test Preparation']);
    expect(titles(['6']), ['PTE'], reason: '"6" is an id, not a name');
    expect(titles(['Photography']), ['Photography']);
    // An id no category list can name is dropped rather than drawn blank.
    expect(titles([99]), isEmpty);
    expect(titles(null), isEmpty);
    // The same interest twice (object + id) is one chip.
    expect(
      titles([
        {'id': 6, 'title': 'PTE'},
        6,
      ]),
      ['PTE'],
    );
  });

  test('interest chips fall back to the ids the app itself saved', () {
    const categories = [
      CategoryModel(id: 6, slug: 'pte', title: 'PTE'),
      CategoryModel(id: 3, slug: 'test-preparation', title: 'Test Preparation'),
    ];
    expect(
      ShowcaseModel.interestsFromIds([3, 6], categories).map((c) => c.title),
      ['Test Preparation', 'PTE'],
    );
    expect(ShowcaseModel.interestsFromIds(const [], categories), isEmpty);
    expect(ShowcaseModel.interestsFromIds([42], categories), isEmpty);
  });

  testWidgets('Home draws the picked interests under the question, and the '
      'rails the admin configured', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    // The live `GET /courses/showcase` shape: admin-named rails including
    // `topRated`, and `interests[]` — one named object and one bare id, which
    // is named from the `/categories` the same page already fetched.
    _FakeHomeService.showcaseBuilder = (categoryId) => {
      'interests': [
        {'id': 1, 'slug': 'development', 'title': 'Development'},
        2,
      ],
      'selectedCategoryId': categoryId,
      'rails': [
        {'key': 'recommended', 'title': 'Recommended for you'},
        {'key': 'topRated', 'title': 'Top rated courses'},
      ],
      'recommended': [_courseJson(41, 'PTE Academic')],
      'topRated': [_courseJson(42, 'IELTS with Chanda')],
    };
    addTearDown(() => _FakeHomeService.showcaseBuilder = null);
    // The singleton is carrying whatever an earlier test left in it.
    locator<HomeCubit>().reset();
    addTearDown(locator<HomeCubit>().reset);

    await tester.pumpWidget(
      _host(
        BlocProvider<HomeCubit>.value(
          value: locator<HomeCubit>()..ensureLoaded(),
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The question is the line the chips read as an answer to, so it has to be
    // on screen for every account — a filled-in bio used to take its slot.
    expect(find.text('What do you want to learn today?'), findsOneWidget);
    expect(find.text('Your interests'), findsOneWidget);
    expect(find.text('Development'), findsWidgets);
    expect(
      find.text('Business'),
      findsWidgets,
      reason: 'interest sent as a bare id, named from /categories',
    );
    // The rail the legacy shape has no room for, under the backend's title.
    expect(find.text('Top rated courses'), findsOneWidget);
    expect(find.text('IELTS with Chanda'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the interest chips survive a showcase that sends none', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    // No `interests[]` at all — the hole the client reported, and the one
    // thing about this feature the app cannot verify from here. The chips
    // come from the preference ids the app itself PUT.
    _FakeHomeService.showcaseBuilder = (categoryId) => {
      'rails': [
        {'key': 'recommended', 'title': 'Recommended for you'},
      ],
      'recommended': [_courseJson(43, 'PTE Academic')],
    };
    addTearDown(() => _FakeHomeService.showcaseBuilder = null);
    final profile = locator<ProfileCubit>();
    await profile.savePreferences([2]);
    addTearDown(profile.reset);
    locator<HomeCubit>().reset();
    addTearDown(locator<HomeCubit>().reset);

    await tester.pumpWidget(
      _host(
        BlocProvider<HomeCubit>.value(
          value: locator<HomeCubit>()..ensureLoaded(),
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Your interests'), findsOneWidget);
    expect(find.text('Business'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('a category chip is a server round-trip, not a local filter', () async {
    _FakeHomeService.showcaseCategoryIds.clear();
    final cubit = HomeCubit(_FakeHomeService(), locator<AuthCubit>());
    addTearDown(cubit.close);

    await cubit.loadDashboard();
    await cubit.selectCategory(6);
    expect(cubit.state.selectedCategoryId, 6);
    // Tapping the selected chip again clears it.
    await cubit.selectCategory(6);
    expect(cubit.state.selectedCategoryId, isNull);

    expect(
      _FakeHomeService.showcaseCategoryIds,
      [null, 6, null],
      reason:
          'the backend builds "Popular in PTE" from categoryId, so the '
          'chip has to refetch — filtering the cached rails locally is what '
          'made picking PTE change nothing on screen',
    );
  });

  test("ensureLoaded drops the previous session's feed", () async {
    final auth = locator<AuthCubit>();
    // Awaited, unlike `_signIn()`: `onAuthenticated` writes the user cache
    // before it emits, so the session is only live on the far side of it.
    await auth.onAuthenticated(_FakeAuthService.user);
    addTearDown(_signIn);
    final cubit = HomeCubit(_FakeHomeService(), auth);
    addTearDown(cubit.close);

    await cubit.ensureLoaded();
    expect(cubit.state.status, HomeStatus.success);
    final first = cubit.state.data;

    // Same account: still a no-op, which is what lets the nav shell call this
    // on every rebuild and lets Explore share the fetch.
    await cubit.ensureLoaded();
    expect(cubit.state.data, same(first));

    // A different session must not inherit a personalised feed. Crossing
    // between an account and a guest used to leave the previous feed (and
    // its interest chips) on screen until a manual pull-to-refresh, because
    // the only thing that ever cleared the cache was an explicit reset on
    // sign-out.
    auth.continueAsGuest();
    await cubit.ensureLoaded();
    expect(cubit.state.data, isNot(same(first)));
  });

  test('the showcase fallback still filters by category', () async {
    final api = _RecordingApiClient()
      ..notFound.add(ApiEndpoints.coursesShowcase);
    final service = HomeServiceImpl(api);

    await service.fetchShowcase(categoryId: 6);

    final rails = api.calls.where((c) => c.path == ApiEndpoints.courses);
    expect(rails, isNotEmpty);
    expect(
      rails.every((c) => c.query?['categoryId'] == 6),
      isTrue,
      reason:
          'the 404 fallback used to call the three unparameterised '
          'endpoints and throw categoryId away, so on a backend without '
          '/courses/showcase the chips went silently inert again',
    );
    expect(
      api.calls.map((c) => c.path),
      isNot(contains(ApiEndpoints.coursesRecommended)),
      reason:
          '/courses/recommended takes no category filter, so it cannot '
          'serve the recommended rail once a chip is picked',
    );
  });

  // ── Seats, and the admin's hide switch ────────────────────────────────────
  // A full cohort must stop being advertised, and the admin must be able to
  // pull any course at any time. The app is defence in depth here, not the
  // enforcement point — `isHiddenFromApp` doesn't ship on the list endpoints
  // yet (see CLAUDE.md §7e), so these filters only bite once it does, while
  // the sold-out half works today off `seatsLeft`.

  test('seat capacity is read, and an uncapped course is never sold out', () {
    CourseModel parse(Map<String, dynamic> extra) =>
        CourseModel.fromJson(_courseJson(1, 'Course')..addAll(extra));

    // The live `PTE Academic` row.
    final open = parse({'totalSeats': 12, 'seatsLeft': 6});
    expect(open.seatsRemaining, 6);
    expect(open.isSoldOut, isFalse);
    expect(open.isBrowsable, isTrue);
    expect(open.seatsLabel, '6 of 12 seats left');

    final full = parse({'totalSeats': 12, 'seatsLeft': 0});
    expect(full.isSoldOut, isTrue);
    expect(full.isBrowsable, isFalse);
    expect(full.seatsLabel, 'Sold out — all 12 seats taken');

    // Six of the seven live courses look like this. Reading a null capacity as
    // zero would mark the whole catalogue sold out and empty the app.
    final uncapped = parse(const {});
    expect(uncapped.seatsRemaining, isNull);
    expect(uncapped.isSoldOut, isFalse);
    expect(uncapped.isBrowsable, isTrue);
    expect(uncapped.seatsLabel, isNull, reason: 'the row hides, not "0 seats"');
    expect(parse({'totalSeats': 0}).isSoldOut, isFalse);

    // `seatsLeft` is detail-and-list, `enrolledCount` detail-only — derive
    // from whichever arrived.
    expect(parse({'totalSeats': 12, 'enrolledCount': 12}).isSoldOut, isTrue);
    expect(parse({'totalSeats': 12, 'enrolledCount': 5}).seatsRemaining, 7);
    // A capacity with nothing to measure against isn't an answer.
    expect(parse({'totalSeats': 12}).isSoldOut, isFalse);
    // Never a negative count, however the backend oversells.
    expect(parse({'totalSeats': 12, 'seatsLeft': -3}).seatsRemaining, 0);

    expect(
      parse({'seatsLeft': 1, 'totalSeats': 12}).seatsLabel,
      'Last seat of 12',
    );
  });

  test("the admin's hide switch is read, and defaults to visible", () {
    CourseModel parse(Map<String, dynamic> extra) =>
        CourseModel.fromJson(_courseJson(1, 'Course')..addAll(extra));

    expect(parse({'isHiddenFromApp': true}).isBrowsable, isFalse);
    expect(parse({'is_hidden_from_app': true}).isBrowsable, isFalse);
    expect(parse({'isHiddenFromApp': false}).isBrowsable, isTrue);
    // The list endpoints don't send the field at all today. A payload that
    // doesn't mention it must leave the course visible — defaulting the other
    // way would hide the entire catalogue on a field rename.
    expect(parse(const {}).isHiddenFromApp, isFalse);
    expect(parse(const {}).isBrowsable, isTrue);
  });

  test(
    'browsable filters discovery, notWithdrawn keeps a saved sold-out course',
    () {
      final courses = [
        CourseModel.fromJson(_courseJson(51, 'Open')),
        CourseModel.fromJson(
          _courseJson(52, 'Full')..addAll({'totalSeats': 8, 'seatsLeft': 0}),
        ),
        CourseModel.fromJson(
          _courseJson(53, 'Pulled')..addAll({'isHiddenFromApp': true}),
        ),
      ];
      expect(courses.browsable.map((c) => c.id), [51]);
      // The wishlist's rule: a withdrawal is honoured, but a course the student
      // deliberately saved isn't deleted from under them just because it filled.
      expect(courses.notWithdrawn.map((c) => c.id), [51, 52]);
    },
  );

  testWidgets('a full course is gone from the showcase rails', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    _FakeHomeService.showcaseBuilder = (categoryId) => {
      'rails': [
        {'key': 'recommended', 'title': 'Recommended for you'},
        {'key': 'popular', 'title': 'Popular courses'},
      ],
      'recommended': [
        _courseJson(61, 'Open Course'),
        _courseJson(62, 'Full Course')
          ..addAll({'totalSeats': 8, 'seatsLeft': 0}),
        _courseJson(63, 'Pulled Course')..addAll({'isHiddenFromApp': true}),
      ],
      // Every course in this rail is unavailable, so the rail — header
      // included — must disappear rather than draw an empty strip.
      'popular': [
        _courseJson(64, 'Also Full')..addAll({'totalSeats': 4, 'seatsLeft': 0}),
      ],
    };
    addTearDown(() => _FakeHomeService.showcaseBuilder = null);
    locator<HomeCubit>().reset();
    addTearDown(locator<HomeCubit>().reset);

    await tester.pumpWidget(
      _host(
        BlocProvider<HomeCubit>.value(
          value: locator<HomeCubit>()..ensureLoaded(),
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Open Course'), findsOneWidget);
    expect(find.text('Full Course'), findsNothing);
    expect(find.text('Pulled Course'), findsNothing);
    expect(
      find.text('Popular courses'),
      findsNothing,
      reason: 'a rail left with nothing sellable hides its header too',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full course is not findable in search', (tester) async {
    _usePhoneViewport(tester);
    _FakeHomeService.searchResults = [
      _courseJson(71, 'Searchable Course'),
      _courseJson(72, 'Full Course')..addAll({'totalSeats': 6, 'seatsLeft': 0}),
      _courseJson(73, 'Pulled Course')..addAll({'isHiddenFromApp': true}),
    ];
    addTearDown(() => _FakeHomeService.searchResults = null);

    await tester.pumpWidget(_host(const SearchScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Searchable Course'), findsOneWidget);
    expect(find.text('Full Course'), findsNothing);
    expect(find.text('Pulled Course'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the wishlist keeps a sold-out course, marked', (tester) async {
    _usePhoneViewport(tester);
    final course = CourseModel.fromJson(
      _courseJson(81, 'Saved But Full')
        ..addAll({'totalSeats': 10, 'seatsLeft': 0}),
    );
    await tester.pumpWidget(
      _host(Scaffold(body: WishlistCourseCard(course: course))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Still on screen — the student saved it on purpose — but it says so, over
    // the artwork, where it costs the fixed-height grid cell no room.
    expect(find.text('Saved But Full'), findsOneWidget);
    expect(find.text('Sold out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Course detail: a full course refuses checkout and says why', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 27)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The bar names the specific reason, not the generic "Closed" — a full
    // room and a started cohort are different things to a buyer.
    expect(find.text('Seats'), findsOneWidget);
    expect(find.text('Sold out'), findsWidgets);
    expect(find.text('Enroll now'), findsNothing);
    expect(find.text('Enrollment closed'), findsNothing);
    expect(find.text('Total'), findsNothing);
    // And the capacity is stated in the meta list.
    expect(find.textContaining('all 12 seats taken'), findsOneWidget);

    await tester.tap(find.text('Sold out').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Checkout'), findsNothing);
    expect(find.textContaining('This course is full'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Course detail: a course the admin pulled cannot be bought', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    // Reachable only by someone who already had the link — it is filtered out
    // of every list the app draws.
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 28)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('Not available'), findsOneWidget);
    expect(find.text('Enroll now'), findsNothing);

    await tester.tap(find.text('Not available'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Checkout'), findsNothing);
    expect(
      find.textContaining('no longer available in the app'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full cohort does not revoke an enrolled student', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 29)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Closing the door doesn't affect the people already through it.
    expect(find.text('Go to course'), findsOneWidget);
    expect(find.text('Enrolled'), findsOneWidget);
    expect(find.text('Sold out'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('an instructor keeps their name when every course is full', () {
    // `GET /instructors/:id` sends no `id`, `name` or `image` — identity comes
    // off the embedded courses. Reading the *filtered* list for that blanked
    // the name of anyone whose whole catalogue happened to be sold out.
    final instructor = InstructorModel.fromJson({
      'headline': 'I build devs, not just apps.',
      'courses': [
        _courseJson(91, 'Full Course')
          ..addAll({'totalSeats': 4, 'seatsLeft': 0}),
      ],
    });
    expect(instructor.name, 'Ram Karki');
    expect(instructor.courses, isEmpty);
  });

  // ── A free trial is not a free course ─────────────────────────────────────

  testWidgets(
    'Course detail: a priced course with a free trial shows its price, not '
    '"Free"',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 30)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Three of the seven live courses look like this: Rs. 5,000–6,000 with a
      // one-or-two-class trial, the trial shipping as a Rs. 0 bundle. That
      // bundle makes `hasFreeOption` true, which used to print "Free" in the
      // price slot and tell the buyer the course cost nothing.
      expect(find.text('Total'), findsOneWidget);
      // `findsWidgets`: the sticky bar states it, and so does the price tag on
      // each "Students also bought" card below.
      expect(find.text('Rs. 999'), findsWidgets);
      expect(
        find.text('Free'),
        findsNothing,
        reason: 'a trial is a sample of a paid course, not a free course',
      );
      expect(find.text('Price'), findsNothing);
      expect(find.text('Enroll for free'), findsNothing);
      // The trial is still offered — it just says what it is.
      expect(find.text('Start free trial'), findsOneWidget);

      // And it still opens the picker, where the Rs. 0 trial is selectable.
      await tester.tap(find.text('Start free trial'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Checkout'), findsOneWidget);
      expect(find.text('Start a free trial'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Course detail: a paid course with no readable price does not claim "Free"',
    (tester) async {
      _usePhoneViewport(tester);
      _signIn();
      await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 31)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // `displayPrice` is null and the course is not free. "Free" used to
      // stand in — the one substitution that must never happen on a paid
      // course. A dash says "we don't know".
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('Free'), findsNothing);
      expect(find.text('Enroll now'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a genuinely free course still reads "Free"', (tester) async {
    _usePhoneViewport(tester);
    _signIn();
    // Course 26 is free outright (`isFree: true`, no price). Nothing above
    // may cost it its own label.
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 26)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Price'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);
    expect(find.text('—'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Course detail withholds the enrolled-student count', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _signIn();
    await tester.pumpWidget(_host(const CourseDetailScreen(courseId: 1)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The payload carries `studentsCount: 6`. Early on that figure is single
    // digits, and "6 students" beside the price reads as an empty classroom —
    // it sells the course worse than saying nothing. Same call the instructor
    // profile already made for its "Total students" stat.
    expect(find.textContaining('students'), findsNothing);
    expect(find.text('6 students'), findsNothing);
    // The rating line itself stays — that half is worth showing.
    expect(find.text('(1 rating)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('an offer belongs to the learn screen, never the course page', () {
    CourseModuleModel module(int id, String title, {String? type}) =>
        CourseModuleModel.fromJson({
          'id': id,
          'title': title,
          'type': ?type,
          'status': 'completed',
          'isUnlocked': true,
        });
    final modules = [
      module(40, 'Refer a friend', type: 'offer'),
      module(41, 'Free live classes', type: 'promotion'),
      module(42, 'Day one'),
    ];

    // The course page draws promo slots but not offers: the backend only sends
    // an offer to an enrolled student, so on the public page it would be a
    // promo aimed at people who can't answer it.
    final detail = CourseDetailState(
      status: CourseDetailStatus.success,
      modules: modules,
    );
    expect(detail.promoModules.map((m) => m.id), [41]);
    expect(detail.promoModules.any((m) => m.type == ModuleType.offer), isFalse);

    // Inside the course it gets its own tab in the day strip, where the
    // student can actually respond to it.
    final learn = LearnState(status: LearnStatus.success, modules: modules);
    expect(learn.dayStripModules.map((m) => m.id), containsAll([40, 42]));
    expect(moduleTabLabels(learn.dayStripModules).first, 'Offer');
  });

  test('"Your progress" is corrected against the classes already held', () {
    CourseModuleModel klass(int id, {String status = 'completed'}) =>
        CourseModuleModel.fromJson({
          'id': id,
          'title': 'D$id',
          'status': status,
          'isUnlocked': true,
        });
    final classes = [
      klass(1),
      klass(2),
      klass(3),
      klass(4),
      klass(5),
      klass(6, status: 'scheduled'),
      // A slot card is not a class and must not be counted as one.
      CourseModuleModel.fromJson({
        'id': 7,
        'title': 'Refer a friend',
        'type': 'offer',
        'isUnlocked': true,
      }),
    ];

    // The reported symptom: five classes marked completed in `/modules`, and
    // `/courses/:id/progress` answering 0 of 0. The strip used to hide (total
    // 0) or read "0 of 6" under a day strip showing five finished classes.
    final behind = LearnState(
      status: LearnStatus.success,
      modules: classes,
      progress: CourseProgressModel.fromJson(const {
        'totalModules': 0,
        'completedModules': 0,
        'progressPercent': 0,
      }),
    );
    expect(behind.displayProgress?.totalModules, 6);
    expect(behind.displayProgress?.completedModules, 5);
    expect(behind.displayProgress?.fraction, closeTo(5 / 6, 0.001));

    // Only ever corrected *upwards* — a backend tracking something richer
    // than the app can see (attendance, partial credit) always wins.
    final ahead = LearnState(
      status: LearnStatus.success,
      modules: classes,
      progress: CourseProgressModel.fromJson(const {
        'totalModules': 11,
        'completedModules': 9,
        'progressPercent': 82,
      }),
    );
    expect(ahead.displayProgress?.totalModules, 11);
    expect(ahead.displayProgress?.completedModules, 9);
    expect(ahead.displayProgress?.progressPercent, 82);

    // Nothing to show at all stays nothing — the strip hides.
    expect(
      const LearnState(status: LearnStatus.success).displayProgress,
      isNull,
    );
  });

  test('search results put the course you typed for first', () {
    // The live shape of `search=design`: the backend substring-matches the
    // description, so PTE Academic comes back because its description says
    // "designed", and it can arrive *above* the Graphic Design course.
    _FakeHomeService.searchResults = [
      _courseJson(101, 'PTE Academic'),
      _courseJson(102, 'Entrance Preparation')
        ..['category'] = {'id': 9, 'slug': 'design', 'title': 'Design'},
      _courseJson(103, 'Graphic Design with AI'),
      _courseJson(104, 'Design'),
      _courseJson(105, 'Designing for Mobile'),
    ];
    addTearDown(() => _FakeHomeService.searchResults = null);

    final cubit = SearchCubit(_FakeHomeService());
    addTearDown(cubit.close);
    return cubit.loadInitial(query: 'design').then((_) {
      expect(cubit.state.results.map((c) => c.id), [
        104, // exact title
        105, // title starts with it
        103, // title contains it
        102, // category
        101, // description only — last, not dropped
      ]);
    });
  });

  testWidgets('the search field carries a magnifier and a clear button', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    _FakeHomeService.searchResults = [_courseJson(106, 'PTE Academic')];
    addTearDown(() => _FakeHomeService.searchResults = null);

    await tester.pumpWidget(_host(const SearchScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
    // Nothing typed yet — nothing to clear.
    expect(find.byIcon(Icons.close_rounded), findsNothing);

    await tester.enterText(find.byType(TextField), 'pte');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // Holding backspace through a long query used to be the only way back.
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('pte'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

/// An ad on screen, found by its title. Banners draw the creative alone (no
/// title text over it), so the title can't be found as text.
Finder _adTitled(String title) => find.byWidgetPredicate(
  (w) => switch (w) {
    AdvertisementCard(:final ad) => ad.title == title,
    AdvertisementInlineCard(:final ad) => ad.title == title,
    AdvertisementAnnouncementBar(:final ad) => ad.title == title,
    _ => false,
  },
  description: 'ad "$title"',
);
