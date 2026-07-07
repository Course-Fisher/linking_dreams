/// Domain model for the Home dashboard, parsed from the sample JSONPlaceholder
/// user endpoint (`/users/1`).
///
/// Kept as a plain immutable value object with a hand-written [fromJson] so the
/// feature compiles without codegen. If this grows, promote it to
/// `freezed` + `json_serializable` like the rest of the app.
class HomeData {
  const HomeData({
    required this.name,
    required this.username,
    required this.stats,
  });

  final String name;
  final String username;
  final List<HomeStat> stats;

  /// Maps the JSONPlaceholder user shape into our dashboard model, flattening a
  /// few nested fields into displayable [HomeStat]s.
  factory HomeData.fromJson(Map<String, dynamic> json) {
    final address = json['address'] as Map<String, dynamic>? ?? const {};
    final company = json['company'] as Map<String, dynamic>? ?? const {};

    return HomeData(
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      stats: [
        HomeStat(label: 'Company', value: company['name'] as String? ?? '—'),
        HomeStat(label: 'City', value: address['city'] as String? ?? '—'),
        HomeStat(label: 'Website', value: json['website'] as String? ?? '—'),
      ],
    );
  }
}

/// A single labelled metric shown on the dashboard (e.g. "City" · "Gwenborough").
class HomeStat {
  const HomeStat({required this.label, required this.value});

  final String label;
  final String value;
}
