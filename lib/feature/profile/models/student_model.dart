import '../../auth/models/auth_user.dart';

/// The signed-in student's profile, from `GET /students/me`.
///
/// Field names beyond the documented `name`/`email`/`phoneNumber`/`bio` aren't
/// fully specified, so the id and avatar are parsed defensively.
class StudentModel {
  const StudentModel({
    required this.id,
    required this.name,
    required this.email,
    this.phoneNumber,
    this.bio,
    this.accountType,
    this.avatarUrl,
    this.whatsappNumber,
    this.academic,
    this.dateOfBirth,
    this.occupation,
    this.currentAddress,
    this.homeAddress,
    this.phoneNumberVerified,
    this.isProfileComplete,
    this.missingFields = const [],
    this.needsInterests = false,
  });

  final String id;
  final String name;
  final String email;
  final String? phoneNumber;
  final String? bio;
  final String? accountType;
  final String? avatarUrl;

  /// Optional — the phone number is the required one.
  final String? whatsappNumber;

  /// Academic background — a `value` from `GET /students/me/options`
  /// (`academicBackgrounds`). Older accounts may still hold free text.
  final String? academic;
  final DateTime? dateOfBirth;

  /// A `value` from `GET /students/me/options` (`occupations`).
  final String? occupation;

  /// Where the student lives now. The legacy `address` field mirrors it.
  final String? currentAddress;

  /// Permanent / home address.
  final String? homeAddress;

  final bool? phoneNumberVerified;

  /// The backend's own verdict — it means only "has a phone number", which is
  /// what gates a free trial or enrolment. Null on a payload that predates it.
  final bool? isProfileComplete;

  /// The starred profile fields that are still empty, by API name: `name`,
  /// `phoneNumber`, `dateOfBirth`, `academic`, `currentAddress`,
  /// `homeAddress`. Drives the "complete your profile" prompt.
  final List<String> missingFields;

  /// True until the student saves interests or skips the interests screen
  /// (`GET /students/me`'s `needsInterests`). The router shows the interests
  /// screen before Home while it holds.
  final bool needsInterests;

  /// Legacy name for [currentAddress].
  String? get address => currentAddress;

  /// Whether the student has the phone number a free trial / enrolment needs.
  /// Trusts the server when it says; otherwise checks the number itself.
  bool get isComplete =>
      isProfileComplete ?? (phoneNumber?.trim().isNotEmpty ?? false);

  /// The phone number is the only field that blocks a free trial.
  bool get hasPhoneNumber => isComplete;

  /// Uppercase initials for the avatar fallback (e.g. "Asha Sharma" → "AS").
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  /// Builds a profile from the signed-in session's user.
  ///
  /// `AuthUser` already carries every field this app renders in the profile
  /// header — name, email, image, accountType, bio — and `AuthCubit` restores
  /// it from the secure on-disk cache at launch, *before* any network call. So
  /// the header can paint immediately from this and refine itself when
  /// `GET /students/me` lands, instead of showing a shimmer for the length of a
  /// round trip that mostly returns what we already had.
  factory StudentModel.fromAuthUser(AuthUser user) {
    return StudentModel(
      id: user.id,
      name: user.name,
      email: user.email,
      phoneNumber: user.phoneNumber,
      bio: user.bio,
      accountType: user.accountType,
      avatarUrl: user.image,
    );
  }

  factory StudentModel.fromJson(Map<String, dynamic> json) {
    // Some backends wrap the user under `user` / `student`.
    final data = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : (json['student'] is Map<String, dynamic>
              ? json['student'] as Map<String, dynamic>
              : json);
    return StudentModel(
      id: data['id']?.toString() ?? '',
      name: data['name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      phoneNumber: data['phoneNumber'] as String?,
      bio: data['bio'] as String?,
      accountType: data['accountType'] as String?,
      avatarUrl:
          data['image'] as String? ??
          data['avatarUrl'] as String? ??
          data['avatar'] as String?,
      whatsappNumber:
          (data['whatsappNumber'] ??
                  data['whatsapp'] ??
                  data['whatsapp_number'])
              as String?,
      academic: data['academic'] as String?,
      dateOfBirth: DateTime.tryParse(
        (data['dateOfBirth'] ?? data['date_of_birth'] ?? data['dob'])
                ?.toString() ??
            '',
      ),
      occupation: data['occupation'] as String?,
      currentAddress:
          (data['currentAddress'] ?? data['address']) as String?,
      homeAddress: data['homeAddress'] as String?,
      phoneNumberVerified: data['phoneNumberVerified'] as bool?,
      isProfileComplete:
          (data['isProfileComplete'] ?? data['is_profile_complete']) as bool?,
      missingFields: data['missingFields'] is List
          ? (data['missingFields'] as List).map((e) => '$e').toList()
          : const [],
      needsInterests: data['needsInterests'] == true,
    );
  }

  StudentModel copyWith({
    String? name,
    String? phoneNumber,
    String? bio,
    String? avatarUrl,
    String? whatsappNumber,
    String? academic,
    DateTime? dateOfBirth,
    String? occupation,
    String? currentAddress,
    String? homeAddress,
    bool? phoneNumberVerified,
    bool? isProfileComplete,
    List<String>? missingFields,
    bool? needsInterests,
  }) {
    return StudentModel(
      id: id,
      name: name ?? this.name,
      email: email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      bio: bio ?? this.bio,
      accountType: accountType,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      whatsappNumber: whatsappNumber ?? this.whatsappNumber,
      academic: academic ?? this.academic,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      occupation: occupation ?? this.occupation,
      currentAddress: currentAddress ?? this.currentAddress,
      homeAddress: homeAddress ?? this.homeAddress,
      phoneNumberVerified: phoneNumberVerified ?? this.phoneNumberVerified,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      missingFields: missingFields ?? this.missingFields,
      needsInterests: needsInterests ?? this.needsInterests,
    );
  }
}
