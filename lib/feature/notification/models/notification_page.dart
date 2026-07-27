import 'notification_model.dart';

/// One page of `GET /notifications` — the `data` array plus the `meta` block.
///
/// The API reports `hasNextPage` rather than a total, so "load more" is driven
/// by that flag instead of comparing counts.
class NotificationPage {
  const NotificationPage({
    required this.items,
    required this.page,
    required this.limit,
    required this.hasNextPage,
  });

  final List<NotificationModel> items;
  final int page;
  final int limit;
  final bool hasNextPage;

  factory NotificationPage.fromJson(dynamic json) {
    // Tolerates a bare array as well as the documented `{ data, meta }` wrapper.
    if (json is List) {
      return NotificationPage(
        items: json
            .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        page: 1,
        limit: json.length,
        hasNextPage: false,
      );
    }
    final map = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    final data = map['data'] as List<dynamic>? ?? const [];
    final meta = map['meta'] as Map<String, dynamic>? ?? const {};
    return NotificationPage(
      items: data
          .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      page: (meta['page'] as num?)?.toInt() ?? 1,
      limit: (meta['limit'] as num?)?.toInt() ?? data.length,
      hasNextPage: meta['hasNextPage'] as bool? ?? false,
    );
  }
}
