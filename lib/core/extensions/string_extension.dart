/// Common string helpers used across features.
extension StringX on String {
  String get capitalized =>
      isEmpty ? this : '${this[0].toUpperCase()}${substring(1)}';

  String get titleCase => split(' ').map((w) => w.capitalized).join(' ');

  bool get isValidEmail => RegExp(
        r'^[\w.+-]+@[\w-]+\.[\w.-]+$',
      ).hasMatch(this);

  /// Null/empty-safe truncation with an ellipsis.
  String truncate(int max) =>
      length <= max ? this : '${substring(0, max).trimRight()}…';
}

extension NullableStringX on String? {
  bool get isNullOrBlank => this == null || this!.trim().isEmpty;
  bool get isNotNullOrBlank => !isNullOrBlank;

  String orEmpty() => this ?? '';
}
