/// The signed-in student, as returned by Better Auth (`user` object on
/// sign-in / sign-up / get-session responses).
///
/// Hand-written [fromJson] to stay codegen-free like the rest of the app;
/// promote to `freezed` + `json_serializable` if this grows.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.name,
    this.emailVerified = false,
    this.image,
    this.accountType,
    this.phoneNumber,
    this.bio,
  });

  final String id;
  final String email;
  final String name;
  final bool emailVerified;
  final String? image;
  final String? accountType;
  final String? phoneNumber;
  final String? bio;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id']?.toString() ?? '',
      email: json['email'] as String? ?? '',
      name: json['name'] as String? ?? '',
      emailVerified: json['emailVerified'] as bool? ?? false,
      image: json['image'] as String?,
      accountType: json['accountType'] as String?,
      phoneNumber: json['phoneNumber'] as String?,
      bio: json['bio'] as String?,
    );
  }

  /// Mirror of [AuthUser.fromJson], so a resolved user can be cached verbatim
  /// and rehydrated on the next launch (see `AuthUserCache`).
  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'name': name,
    'emailVerified': emailVerified,
    'image': image,
    'accountType': accountType,
    'phoneNumber': phoneNumber,
    'bio': bio,
  };

  AuthUser copyWith({
    String? name,
    String? image,
    String? phoneNumber,
    String? bio,
    bool? emailVerified,
  }) {
    return AuthUser(
      id: id,
      email: email,
      name: name ?? this.name,
      emailVerified: emailVerified ?? this.emailVerified,
      image: image ?? this.image,
      accountType: accountType,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      bio: bio ?? this.bio,
    );
  }
}
