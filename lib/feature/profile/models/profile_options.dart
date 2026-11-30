/// One choice in a profile dropdown. The app sends [value]; [label] is what
/// the student reads.
class ProfileOption {
  const ProfileOption({required this.value, required this.label});

  final String value;
  final String label;

  factory ProfileOption.fromJson(Map<String, dynamic> json) {
    final value = json['value']?.toString() ?? '';
    return ProfileOption(
      value: value,
      label: (json['label'] as String?)?.trim().isNotEmpty == true
          ? json['label'] as String
          : value,
    );
  }
}

/// The dropdown lists for the profile form, from `GET /students/me/options`.
class ProfileOptions {
  const ProfileOptions({
    this.academicBackgrounds = const [],
    this.occupations = const [],
  });

  final List<ProfileOption> academicBackgrounds;
  final List<ProfileOption> occupations;

  factory ProfileOptions.fromJson(Map<String, dynamic> json) {
    List<ProfileOption> parse(Object? raw) => raw is List
        ? raw
              .whereType<Map<String, dynamic>>()
              .map(ProfileOption.fromJson)
              .where((o) => o.value.isNotEmpty)
              .toList()
        : const [];
    return ProfileOptions(
      academicBackgrounds: parse(json['academicBackgrounds']),
      occupations: parse(json['occupations']),
    );
  }

  /// The label for [value] in [options], or null when it isn't listed (e.g.
  /// free text an older app version saved).
  static String? labelFor(List<ProfileOption> options, String? value) {
    if (value == null) return null;
    for (final option in options) {
      if (option.value == value) return option.label;
    }
    return null;
  }
}
