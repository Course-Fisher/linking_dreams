import '../../../core/index.dart';
import 'advertisement_model.dart';

/// One page of `GET /advertisements`.
///
/// The envelope is `{ data, page, limit, hasMore }` — note there is **no
/// `total`**, so "how many ads are there" is only answerable by paging until
/// [hasMore] is false.
class AdvertisementPage {
  const AdvertisementPage({
    required this.items,
    this.page = 1,
    this.limit = 0,
    this.hasMore = false,
  });

  final List<AdvertisementModel> items;
  final int page;
  final int limit;
  final bool hasMore;

  static const AdvertisementPage empty = AdvertisementPage(items: []);

  /// Tolerates a bare array as well as the documented envelope — the rest of
  /// this API is inconsistent about which it sends, and `parseJsonList` in
  /// core already assumes both are possible.
  factory AdvertisementPage.fromJson(dynamic json) {
    if (json is List) {
      return AdvertisementPage(items: _items(json), hasMore: false);
    }
    if (json is! Map) return AdvertisementPage.empty;
    final map = Map<String, dynamic>.from(json);
    final raw = map['data'];
    return AdvertisementPage(
      items: raw is List ? _items(raw) : const [],
      page: _int(map['page']) ?? 1,
      limit: _int(map['limit']) ?? 0,
      hasMore: map['hasMore'] == true,
    );
  }

  /// Parses each row in isolation: one bad entry costs that entry, not the
  /// page. Both guards matter and neither subsumes the other — the `is Map`
  /// check catches a row that isn't an object at all, the try/catch catches a
  /// row that is one but holds a surprise (a non-String key, a field the
  /// parser can't coerce). Without the second, a single odd row made
  /// `ApiClient` return a `ResultFailure` and the whole inventory vanished.
  static List<AdvertisementModel> _items(List<dynamic> raw) {
    final out = <AdvertisementModel>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      try {
        out.add(AdvertisementModel.fromJson(_stringKeyed(entry)));
      } catch (e) {
        AppLogger.e(
          'Skipped an unparseable advertisement',
          error: e,
          name: 'ADS',
        );
      }
    }
    return out;
  }

  /// `Map<String, dynamic>.from` throws on a non-String key; this drops the
  /// offending entry instead.
  static Map<String, dynamic> _stringKeyed(Map<dynamic, dynamic> raw) => {
    for (final entry in raw.entries)
      if (entry.key is String) entry.key as String: entry.value,
  };
}

int? _int(Object? value) => switch (value) {
  final int i => i,
  final num n => n.toInt(),
  final String s => int.tryParse(s.trim()),
  _ => null,
};
