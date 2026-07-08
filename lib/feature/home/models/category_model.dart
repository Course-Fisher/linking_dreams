/// A course category, e.g. "Mobile Development". Returned standalone by
/// `GET /categories` and nested inside [CourseModel.category].
class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.slug,
    required this.title,
    this.description,
  });

  final int id;
  final String slug;
  final String title;
  final String? description;

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'] as int? ?? 0,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
    );
  }
}
