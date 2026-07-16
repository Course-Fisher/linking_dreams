import 'category_model.dart';
import 'course_section_summary.dart';
import 'teacher_model.dart';

enum CourseLevel { beginner, intermediate, advanced, unknown }

enum CourseType { online, offline, private, unknown }

CourseLevel _levelFromJson(String? value) => switch (value) {
  'beginner' => CourseLevel.beginner,
  'intermediate' => CourseLevel.intermediate,
  'advanced' => CourseLevel.advanced,
  _ => CourseLevel.unknown,
};

CourseType _typeFromJson(String? value) => switch (value) {
  'online' => CourseType.online,
  'offline' => CourseType.offline,
  'private' => CourseType.private,
  _ => CourseType.unknown,
};

/// A course as returned by `GET /courses`, `/courses/recommended` and
/// `/courses/:id` (list/recommended shape — `sections` is detail-only).
class CourseModel {
  const CourseModel({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    required this.isFree,
    required this.level,
    required this.type,
    required this.isFeatured,
    this.price,
    this.discountedPrice,
    this.thumbnail,
    this.promotionalVideo,
    this.category,
    this.teacher,
    this.sectionsCount,
    this.avgRating,
    this.sections,
  });

  final int id;
  final String slug;
  final String title;
  final String description;
  final bool isFree;
  final CourseLevel level;
  final CourseType type;
  final bool isFeatured;

  /// Decimal string, or null for free courses.
  final String? price;

  /// Decimal string, or null when there's no active discount.
  final String? discountedPrice;
  final String? thumbnail;
  final String? promotionalVideo;
  final CategoryModel? category;
  final TeacherModel? teacher;
  final int? sectionsCount;
  final double? avgRating;

  /// Populated only on `GET /courses/:id` — the course's published sections.
  final List<CourseSectionSummary>? sections;

  /// The price to show front-and-centre: the discounted price when present,
  /// else the base price.
  double? get displayPrice => double.tryParse(discountedPrice ?? price ?? '');

  double? get originalPrice => double.tryParse(price ?? '');

  bool get hasDiscount => discountedPrice != null && discountedPrice != price;

  factory CourseModel.fromJson(Map<String, dynamic> json) {
    return CourseModel(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      isFree: json['isFree'] as bool? ?? false,
      level: _levelFromJson(json['level'] as String?),
      type: _typeFromJson(json['type'] as String?),
      isFeatured: json['isFeatured'] as bool? ?? false,
      price: json['price'] as String?,
      discountedPrice: json['discountedPrice'] as String?,
      thumbnail: json['thumbnail'] as String?,
      promotionalVideo: json['promotionalVideo'] as String?,
      category: json['category'] is Map<String, dynamic>
          ? CategoryModel.fromJson(json['category'] as Map<String, dynamic>)
          : null,
      teacher: json['teacher'] is Map<String, dynamic>
          ? TeacherModel.fromJson(json['teacher'] as Map<String, dynamic>)
          : null,
      sectionsCount: json['sectionsCount'] as int?,
      avgRating: 4 ?? (json['avgRating'] as num?)?.toDouble(),
      sections: (json['sections'] as List<dynamic>?)
          ?.map((e) => CourseSectionSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
