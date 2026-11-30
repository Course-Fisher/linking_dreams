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
    'topRated' => 'Top rated courses',
    'trending' => 'Trending courses',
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

  /// [interests] with every id-only entry named from [categories], and
  /// anything still nameless dropped.
  ///
  /// `PUT /students/me/preferences` takes **category ids**, so `interests[]`
  /// can legitimately come back as ids rather than objects — and an id has no
  /// text to put on a chip. The names are already on the Home payload
  /// (`/categories`, fetched for the chip row anyway), so this looks them up
  /// instead of dropping the interest and leaving the student with no chips
  /// and no explanation.
  List<CategoryModel> resolvedInterests(List<CategoryModel> categories) =>
      _resolve(interests, categories);

  /// The student's saved preference ids as named categories.
  ///
  /// The fallback for a showcase payload that carries no `interests[]` at all:
  /// the app already knows which categories the student picked (it is what it
  /// PUT), so the chips never have to depend on the backend echoing them back.
  static List<CategoryModel> interestsFromIds(
    List<int> categoryIds,
    List<CategoryModel> categories,
  ) => _resolve(
    categoryIds
        .map((id) => CategoryModel(id: id, slug: '', title: ''))
        .toList(),
    categories,
  );

  static List<CategoryModel> _resolve(
    List<CategoryModel> interests,
    List<CategoryModel> categories,
  ) {
    if (interests.isEmpty) return const [];
    final byId = {
      for (final category in categories)
        if (category.id != 0) category.id: category,
    };
    final out = <CategoryModel>[];
    for (final interest in interests) {
      final named = interest.title.isNotEmpty ? interest : byId[interest.id];
      if (named == null || named.title.isEmpty) continue;
      if (out.any((c) => c.id == named.id && c.title == named.title)) continue;
      out.add(named);
    }
    return out;
  }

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
    final rawRails = json['rails'] is List ? json['rails'] as List : const [];
    final rails = rawRails
        .map(ShowcaseRail.fromJson)
        .whereType<ShowcaseRail>()
        .toList();
    // A rail may carry its own cards (`rails[i].courses`) instead of pointing
    // at a top-level array of the same key.
    final nested = <String, List<dynamic>>{
      for (final raw in rawRails)
        if (raw is Map<String, dynamic> &&
            raw['key'] != null &&
            (raw['courses'] ?? raw['items']) is List)
          raw['key'].toString().trim(): (raw['courses'] ?? raw['items']) as List,
    };
    // A payload without `rails` still carries the arrays — draw the ones that
    // are there, in the documented order.
    final keys = rails.isEmpty
        ? const ['recommended', 'popular', 'topRated', 'trending', 'featured']
              .where((k) => json[k] is List)
              .map(
                (k) =>
                    ShowcaseRail(key: k, title: ShowcaseRail._defaultTitle(k)),
              )
              .toList()
        : rails;
    final courses = <String, List<CourseModel>>{
      for (final rail in keys)
        // `.browsable`: a sold-out or admin-withdrawn course never reaches a
        // rail. Filtering here rather than in the view keeps `coursesFor` and
        // `isEmpty` agreeing, so a rail whose every course is gone hides
        // itself — header included — exactly as an empty one from the server
        // does.
        // A key whose field isn't a list of cards is one this build can't
        // read — it gets no courses, so its rail hides like an empty one.
        rail.key:
            (json[rail.key] is List
                    ? json[rail.key] as List
                    : nested[rail.key] ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CourseModel.fromJson)
            .browsable,
    };
    return ShowcaseModel(
      rails: keys,
      coursesByKey: courses,
      interests: _interestsFromJson(json['interests']),
    );
  }

  /// `interests[]` as categories. Tolerates full category objects, bare ids
  /// and plain names.
  ///
  /// An id-only entry is **kept with an empty title** rather than dropped —
  /// [resolvedInterests] names it from `/categories`. Dropping it here is
  /// what made "my interests aren't showing" indistinguishable from "I have
  /// no interests", with nothing in the payload to blame.
  static List<CategoryModel> _interestsFromJson(Object? json) {
    if (json is! List) return const [];
    final out = <CategoryModel>[];
    for (final item in json) {
      final interest = _interestFromJson(item);
      if (interest == null) continue;
      if (out.any((c) => c.id == interest.id && c.title == interest.title)) {
        continue;
      }
      out.add(interest);
    }
    return out;
  }

  static CategoryModel? _interestFromJson(Object? item) {
    switch (item) {
      case Map<String, dynamic> m:
        // `{ "category": {...} }` and a flat category object both appear.
        final nested = m['category'];
        final source = nested is Map<String, dynamic> ? nested : m;
        final id = _idFrom(source['id'] ?? source['categoryId']);
        final title =
            (source['title'] ?? source['name'])?.toString().trim() ?? '';
        if (id == 0 && title.isEmpty) return null;
        return CategoryModel(
          id: id,
          slug: source['slug']?.toString() ?? '',
          title: title,
        );
      // `interests: [1, 6]` — the shape `PUT /students/me/preferences`
      // itself uses.
      case final num n:
        return CategoryModel(id: n.toInt(), slug: '', title: '');
      case final String s:
        final trimmed = s.trim();
        if (trimmed.isEmpty) return null;
        // Checked before treating it as a name: `"6"` is an id, not a
        // category called "6".
        final id = int.tryParse(trimmed);
        return id == null
            ? CategoryModel(id: 0, slug: '', title: trimmed)
            : CategoryModel(id: id, slug: '', title: '');
      default:
        return null;
    }
  }

  static int _idFrom(Object? value) => switch (value) {
    final num n => n.toInt(),
    final String s => int.tryParse(s.trim()) ?? 0,
    _ => 0,
  };
}
