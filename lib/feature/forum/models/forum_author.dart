/// The author of a thread or post. Parsed tolerantly from a nested user object
/// (`author`/`user`/`student`) or flat `authorId`/`authorName` fields.
class ForumAuthor {
  const ForumAuthor({this.id = '', this.name = '', this.image, this.role});

  final String id;
  final String name;
  final String? image;
  final String? role;

  bool get isStaff {
    final r = role?.toLowerCase() ?? '';
    return r.contains('instructor') ||
        r.contains('teacher') ||
        r.contains('admin') ||
        r.contains('owner') ||
        r.contains('staff');
  }

  String get displayName => name.isNotEmpty ? name : 'Member';

  /// The uppercase initial(s) used for the avatar fallback.
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters;
  }

  /// Reads the author from a parent JSON map, checking the common key spellings.
  factory ForumAuthor.fromParent(Map<String, dynamic> json) {
    final nested =
        _mapOf(json['author']) ??
        _mapOf(json['user']) ??
        _mapOf(json['student']) ??
        _mapOf(json['createdBy']);
    return ForumAuthor(
      id:
          _str(nested?['id']) ??
          _str(json['authorId']) ??
          _str(json['userId']) ??
          '',
      name:
          _str(nested?['name']) ??
          _str(nested?['fullName']) ??
          _str(json['authorName']) ??
          '',
      image:
          _str(nested?['image']) ??
          _str(nested?['avatarUrl']) ??
          _str(nested?['avatar']) ??
          _str(nested?['photo']),
      role:
          _str(nested?['role']) ??
          _str(nested?['accountType']) ??
          _str(json['authorRole']),
    );
  }

  static Map<String, dynamic>? _mapOf(dynamic v) =>
      v is Map<String, dynamic> ? v : null;

  static String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }
}
