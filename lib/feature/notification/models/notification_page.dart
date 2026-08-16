import 'notification_model.dart';

/// One page of `GET /notifications` — the `data` array plus its paging fields.
///
/// The API reports a "there is more" flag rather than a total, so "load more"
/// is driven by that instead of comparing counts. The flag is `hasMore` at the
/// top level of the response; an older revision nested `hasNextPage` under a
/// `meta` object, and both are still accepted here.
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
    // Paging lives at the top level; `meta` is the older nesting.
    final meta = map['meta'] as Map<String, dynamic>? ?? const {};
    Object? field(String key) => map[key] ?? meta[key];
    final limit = (field('limit') as num?)?.toInt();

    return NotificationPage(
      items: data
          .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      page: (field('page') as num?)?.toInt() ?? 1,
      limit: limit ?? data.length,
      // With no explicit flag, a *full* page implies there may be another —
      // defaulting to `false` would silently cap the list at the first page.
      hasNextPage:
          field('hasMore') as bool? ??
          field('hasNextPage') as bool? ??
          (limit != null && data.length >= limit),
    );
  }
}
