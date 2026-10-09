import 'category_model.dart';
import 'course_model.dart';

/// One rail of the Home showcase (`rails[]` in `GET /courses/showcase`): the
/// backend names the rail and says what to call it, and [key] matches the
/// array of the same name in the response. Order and titles are the
/// admin's — the app draws them as sent.
class ShowcaseRail {
  const ShowcaseRail({required this.key, required this.title});

  final String key;
  final String title;

  /// The one rail drawn with the large-photo card.
  bool get isFeatured => key == 'featured';

  static ShowcaseRail? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final key = json['key']?.toString().trim();
    if (key == null || key.isEmpty) return null;
    final title = json['title']?.toString().trim();
    return ShowcaseRail(
      key: key,
      title: title == null || title.isEmpty ? _defaultTitle(key) : title,
    );
  }

  static String _defaultTitle(String key) => switch (key) {
    'recommended' => 'Recommended for you',
    'popular' => 'Popular courses',
    'topRated' => 'Top courses',
    'featured' => 'Featured courses',
    _ => key,
  };
}

/// The Home showcase: the rails the admin configured, the courses behind
/// each, and the interests the student picked. Re-fetched with `categoryId`
/// whenever the category chips change, so "Popular in PTE" really is PTE.
class ShowcaseModel {
  const ShowcaseModel({
    required this.rails,
    required this.coursesByKey,
    this.interests = const [],
  });

  final List<ShowcaseRail> rails;

  /// Courses keyed by rail key. A rail with no entry here draws nothing.
  final Map<String, List<CourseModel>> coursesByKey;

  /// The student's selected learning interests (`interests[]`). Empty for
  /// guests and for students who skipped the picker.
  final List<CategoryModel> interests;

  List<CourseModel> coursesFor(ShowcaseRail rail) =>
      coursesByKey[rail.key] ?? const [];

  bool get isEmpty => rails.every((rail) => coursesFor(rail).isEmpty);

  /// The showcase as the pre-`/showcase` endpoints produced it, so the page
  /// still fills when the new endpoint is unavailable.
  factory ShowcaseModel.legacy({
    required List<CourseModel> recommended,
    required List<CourseModel> popular,
    required List<CourseModel> featured,
  }) => ShowcaseModel(
    rails: const [
      ShowcaseRail(key: 'recommended', title: 'Recommended for you'),
      ShowcaseRail(key: 'featured', title: 'Featured courses'),
      ShowcaseRail(key: 'popular', title: 'Popular courses'),
    ],
    coursesByKey: {
      'recommended': recommended,
      'featured': featured,
      'popular': popular,
    },
  );

  factory ShowcaseModel.fromJson(Map<String, dynamic> json) {
    final rails = (json['rails'] as List<dynamic>?)
        ?.map(ShowcaseRail.fromJson)
        .whereType<ShowcaseRail>()
        .toList();
    // A payload without `rails` still carries the arrays — draw the ones that
    // are there, in the documented order.
    final keys = rails == null || rails.isEmpty
        ? const ['recommended', 'popular', 'topRated', 'featured']
              .where((k) => json[k] is List)
              .map(
                (k) =>
                    ShowcaseRail(key: k, title: ShowcaseRail._defaultTitle(k)),
              )
              .toList()
        : rails;
    final courses = <String, List<CourseModel>>{
      for (final rail in keys)
        rail.key: (json[rail.key] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CourseModel.fromJson)
            .toList(),
    };
    return ShowcaseModel(
      rails: keys,
      coursesByKey: courses,
      interests: _interestsFromJson(json['interests']),
    );
  }

  /// `interests[]` as categories. Tolerates full category objects, bare ids
  /// (which can't be named, so they're dropped) and plain names.
  static List<CategoryModel> _interestsFromJson(Object? json) {
    if (json is! List) return const [];
    final out = <CategoryModel>[];
    for (final item in json) {
      switch (item) {
        case Map<String, dynamic> m:
          final nested = m['category'];
          final source = nested is Map<String, dynamic> ? nested : m;
          final id = source['id'] ?? source['categoryId'];
          final title = (source['title'] ?? source['name'])?.toString().trim();
          if (title == null || title.isEmpty) continue;
          out.add(
            CategoryModel(
              id: id is num ? id.toInt() : int.tryParse('$id') ?? 0,
              slug: source['slug']?.toString() ?? '',
              title: title,
            ),
          );
        case String s when s.trim().isNotEmpty:
          out.add(CategoryModel(id: 0, slug: '', title: s.trim()));
        default:
          break;
      }
    }
    return out;
  }
}
