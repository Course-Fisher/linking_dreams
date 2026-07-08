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
  });

  final String id;
  final String name;
  final String email;
  final String? phoneNumber;
  final String? bio;
  final String? accountType;
  final String? avatarUrl;

  /// Uppercase initials for the avatar fallback (e.g. "Asha Sharma" → "AS").
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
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
      avatarUrl: data['image'] as String? ?? data['avatarUrl'] as String?,
    );
  }

  StudentModel copyWith({String? phoneNumber, String? bio}) {
    return StudentModel(
      id: id,
      name: name,
      email: email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      bio: bio ?? this.bio,
      accountType: accountType,
      avatarUrl: avatarUrl,
    );
  }
}
