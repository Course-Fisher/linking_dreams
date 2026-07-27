/// A file attached to a note, resource, assignment, or submission.
///
/// Cloudinary-backed on the server; [cloudinaryPublicId] is echoed back when
/// submitting so the backend can reconcile the upload.
class FileRef {
  const FileRef({
    required this.url,
    this.id,
    this.name,
    this.cloudinaryPublicId,
  });

  final String? id;
  final String url;
  final String? name;
  final String? cloudinaryPublicId;

  /// A friendly label: the given [name], else the URL's last path segment.
  String get displayName {
    if (name != null && name!.trim().isNotEmpty) return name!.trim();
    final segments = Uri.tryParse(url)?.pathSegments ?? const [];
    final last = segments.isNotEmpty ? segments.last : '';
    return last.isNotEmpty ? last : 'Attachment';
  }

  factory FileRef.fromJson(Map<String, dynamic> json) {
    return FileRef(
      id: json['id']?.toString(),
      url: json['url'] as String? ?? '',
      name: json['name'] as String?,
      cloudinaryPublicId: json['cloudinaryPublicId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    if (name != null) 'name': name,
    if (cloudinaryPublicId != null) 'cloudinaryPublicId': cloudinaryPublicId,
  };

  static List<FileRef> listFromJson(dynamic json) {
    if (json is! List) return const [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(FileRef.fromJson)
        .toList();
  }
}
