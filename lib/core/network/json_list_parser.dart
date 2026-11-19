/// Parses a JSON response that is either a plain array (e.g.
/// `/courses/recommended`) or a paginated `{ data: [...] }` wrapper (e.g.
/// `/courses`, `/banners`) into a typed list.
List<T> parseJsonList<T>(
  dynamic json,
  T Function(Map<String, dynamic>) fromJson,
) {
  final list = json is List
      ? json
      : (json is Map<String, dynamic>
                ? json['data'] as List<dynamic>?
                : null) ??
            const [];
  return list.map((e) => fromJson(e as Map<String, dynamic>)).toList();
}
