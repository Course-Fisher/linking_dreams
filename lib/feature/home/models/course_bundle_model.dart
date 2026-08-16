/// An installment bundle for a course — a group of modules that can be
/// purchased together at a specific price. Returned by
/// `GET /courses/:id/modules/bundles`.
class CourseBundleModel {
  const CourseBundleModel({
    required this.id,
    required this.courseId,
    required this.title,
    required this.price,
    required this.order,
    required this.moduleIds,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final int courseId;
  final String? title;
  final String price;
  final int order;
  final List<int> moduleIds;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  double get priceValue => double.tryParse(price) ?? 0.0;

  bool get hasTitle => title != null && title!.trim().isNotEmpty;

  String get displayTitle => hasTitle ? title! : 'Installment ${order + 1}';

  factory CourseBundleModel.fromJson(Map<String, dynamic> json) {
    return CourseBundleModel(
      id: json['id'] as int? ?? 0,
      courseId: json['courseId'] as int? ?? 0,
      title: json['title'] as String?,
      price: json['price'] as String? ?? '0',
      order: json['order'] as int? ?? 0,
      moduleIds:
          (json['moduleIds'] as List<dynamic>?)
              ?.map((e) => e as int)
              .toList() ??
          const [],
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
    );
  }

  CourseBundleModel copyWith({
    int? id,
    int? courseId,
    String? title,
    String? price,
    int? order,
    List<int>? moduleIds,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CourseBundleModel(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      title: title ?? this.title,
      price: price ?? this.price,
      order: order ?? this.order,
      moduleIds: moduleIds ?? this.moduleIds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
