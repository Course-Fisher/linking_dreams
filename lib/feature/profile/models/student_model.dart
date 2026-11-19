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
    this.address,
    this.isProfileComplete,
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

  /// Highest qualification / what they're studying, as free text.
  final String? academic;
  final DateTime? dateOfBirth;
  final String? address;

  /// The backend's own verdict on whether the required fields are filled.
  /// Null on a payload that predates it.
  final bool? isProfileComplete;

  /// Whether the required profile fields are in. Trusts the server when it
  /// says; otherwise the one hard requirement is a phone number.
  bool get isComplete =>
      isProfileComplete ?? (phoneNumber?.trim().isNotEmpty ?? false);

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
      address: data['address'] as String?,
      isProfileComplete:
          (data['isProfileComplete'] ?? data['is_profile_complete']) as bool?,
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
    String? address,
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
      address: address ?? this.address,
      isProfileComplete: isProfileComplete,
    );
  }
}
