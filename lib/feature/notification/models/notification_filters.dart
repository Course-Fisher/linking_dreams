import 'notification_type.dart';

/// One selectable chip from `GET /notifications/filters`.
class NotificationFilterOption {
  const NotificationFilterOption({required this.wire, required this.label});

  /// The value to send back in `?category=` / `?type=`.
  final String wire;

  /// The label to show on the chip.
  final String label;

  /// Accepts either a bare string (`"enrollment"`) or an object carrying a
  /// value + label, since the endpoint is advisory and its exact shape isn't
  /// pinned down by the docs.
  static NotificationFilterOption? tryParse(
    dynamic json, {
    required String Function(String wire) fallbackLabel,
  }) {
    if (json is String) {
      return json.isEmpty
          ? null
          : NotificationFilterOption(wire: json, label: fallbackLabel(json));
    }
    if (json is Map<String, dynamic>) {
      final wire =
          json['value'] as String? ??
          json['key'] as String? ??
          json['type'] as String? ??
          json['category'] as String? ??
          json['id'] as String? ??
          json['name'] as String?;
      if (wire == null || wire.isEmpty) return null;
      final label =
          json['label'] as String? ??
          json['title'] as String? ??
          json['name'] as String?;
      return NotificationFilterOption(
        wire: wire,
        label: label?.isNotEmpty ?? false ? label! : fallbackLabel(wire),
      );
    }
    return null;
  }
}

/// The filter menu the server suggests for the student — categories and types
/// worth offering as chips.
///
/// Advisory only: it never hides anything from the list, it just saves the app
/// hardcoding the chip set. When the call fails the UI falls back to the
/// locally-known [NotificationCategory] values.
class NotificationFilters {
  const NotificationFilters({
    this.categories = const [],
    this.types = const [],
  });

  final List<NotificationFilterOption> categories;
  final List<NotificationFilterOption> types;

  bool get isEmpty => categories.isEmpty && types.isEmpty;

  /// The local fallback used when `/notifications/filters` isn't available.
  static NotificationFilters get fallback => NotificationFilters(
    categories: [
      for (final category in NotificationCategory.values)
        NotificationFilterOption(wire: category.wire, label: category.label),
    ],
  );

  factory NotificationFilters.fromJson(dynamic json) {
    final map = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    return NotificationFilters(
      categories: _parseList(
        map['categories'],
        (wire) => NotificationCategory.fromWire(wire)?.label ?? wire,
      ),
      types: _parseList(
        map['types'],
        (wire) => NotificationType.fromWire(wire) == NotificationType.unknown
            ? wire
            : NotificationType.fromWire(wire).label,
      ),
    );
  }

  static List<NotificationFilterOption> _parseList(
    dynamic raw,
    String Function(String wire) fallbackLabel,
  ) {
    if (raw is! List) return const [];
    return raw
        .map(
          (e) => NotificationFilterOption.tryParse(
            e,
            fallbackLabel: fallbackLabel,
          ),
        )
        .whereType<NotificationFilterOption>()
        .toList();
  }
}
