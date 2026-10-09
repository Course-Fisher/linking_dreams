import 'pending_payment_model.dart';

/// An installment bundle for a course — a group of modules that can be
/// purchased together at a specific price. Returned by
/// `GET /courses/:id/modules/bundles`.
///
/// The response is caller-scoped: alongside the catalogue half (title, price,
/// which modules it covers) each bundle states what *this* student already has
/// — [isUnlocked], [ownedModuleIds], [pricePaid], [purchasedAt]. That's what
/// lets the checkout sheet show an already-bought installment as owned instead
/// of offering to sell it again.
class CourseBundleModel {
  const CourseBundleModel({
    required this.id,
    required this.courseId,
    required this.title,
    required this.price,
    required this.order,
    required this.moduleIds,
    this.access,
    this.isUnlocked = false,
    this.ownedModuleIds = const [],
    this.pricePaid,
    this.purchasedAt,
    this.pendingPayment,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final int courseId;
  final String? title;
  final String price;
  final int order;
  final List<int> moduleIds;

  /// How the student came by this bundle — `"bundle"` when they bought this
  /// installment itself, `"full"` when a whole-course purchase covers it.
  /// Null when they don't own it.
  final String? access;

  /// Whether the student already owns this bundle. Absent means *not* owned:
  /// the safe default here is to keep an option purchasable, since wrongly
  /// marking one owned would strand the student with no way to buy it.
  final bool isUnlocked;

  /// Which of [moduleIds] this student actually holds. Usually all or none,
  /// but a whole-course purchase overlapping a part-bought bundle can leave it
  /// partial — see [isPartiallyOwned].
  final List<int> ownedModuleIds;

  /// What they paid, if they bought it (may differ from [price] after a coupon
  /// or a price change).
  final String? pricePaid;
  final DateTime? purchasedAt;

  /// The student's open manual payment covering this bundle — only its order
  /// id and state. Null when nothing is pending for it.
  final PendingPaymentModel? pendingPayment;

  /// Proof is uploaded and with an admin — not for sale again until that
  /// resolves.
  bool get isInReview => !isOwned && (pendingPayment?.isInReview ?? false);

  /// The Rs. 0 bundle: the course's free trial.
  bool get isFreeTrial => priceValue == 0;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  double get priceValue => double.tryParse(price) ?? 0.0;

  double? get pricePaidValue =>
      pricePaid == null ? null : double.tryParse(pricePaid!);

  bool get hasTitle => title != null && title!.trim().isNotEmpty;

  String get displayTitle => isFreeTrial
      ? 'Free trial'
      : hasTitle
      ? title!
      : 'Installment ${order + 1}';

  /// Already bought — nothing left to sell. Read through the server's
  /// [isUnlocked] first; [purchasedAt] is the fallback for a payload that
  /// records the purchase without restating access.
  bool get isOwned => isUnlocked || purchasedAt != null;

  /// Some but not all of its modules are held — the bundle is still worth
  /// buying, so it stays selectable.
  bool get isPartiallyOwned =>
      !isOwned &&
      ownedModuleIds.isNotEmpty &&
      ownedModuleIds.length < moduleIds.length;

  /// Whether this bundle is what unlocks [moduleId].
  bool covers(int moduleId) => moduleIds.contains(moduleId);

  factory CourseBundleModel.fromJson(Map<String, dynamic> json) {
    List<int> ids(String key) =>
        (json[key] as List<dynamic>?)
            ?.map((e) => e is int ? e : int.tryParse('$e') ?? 0)
            .toList() ??
        const [];
    return CourseBundleModel(
      id: json['id'] as int? ?? 0,
      courseId: json['courseId'] as int? ?? 0,
      title: json['title'] as String?,
      price: json['price'] as String? ?? '0',
      order: json['order'] as int? ?? 0,
      moduleIds: ids('moduleIds'),
      access: json['access'] as String?,
      isUnlocked: json['isUnlocked'] as bool? ?? false,
      ownedModuleIds: ids('ownedModuleIds'),
      pricePaid: json['pricePaid']?.toString(),
      purchasedAt: DateTime.tryParse(json['purchasedAt'] as String? ?? ''),
      pendingPayment: PendingPaymentModel.fromJson(json['pendingPayment']),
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
    String? access,
    bool? isUnlocked,
    List<int>? ownedModuleIds,
    String? pricePaid,
    DateTime? purchasedAt,
    PendingPaymentModel? pendingPayment,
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
      access: access ?? this.access,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      ownedModuleIds: ownedModuleIds ?? this.ownedModuleIds,
      pricePaid: pricePaid ?? this.pricePaid,
      purchasedAt: purchasedAt ?? this.purchasedAt,
      pendingPayment: pendingPayment ?? this.pendingPayment,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
