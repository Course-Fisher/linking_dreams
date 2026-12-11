/// A file attached to a note, resource, assignment, or submission.
///
/// Cloudinary-backed on the server; [cloudinaryPublicId] is echoed back when
/// submitting so the backend can reconcile the upload.
class FileRef {
  const FileRef({
    required this.url,
    this.id,
    this.name,
    this.mimeType,
    this.cloudinaryPublicId,
    this.size,
  });

  final String? id;
  final String url;
  final String? name;

  /// The file's MIME type (`image/png`). Always sent on announcement files;
  /// may be absent elsewhere.
  final String? mimeType;
  final String? cloudinaryPublicId;

  /// Bytes, when the server says.
  final int? size;

  /// "1.2 MB" / "340 KB", or null when the size isn't known.
  String? get sizeLabel {
    final bytes = size;
    if (bytes == null || bytes <= 0) return null;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Whether this file should be shown inline as a picture rather than listed
  /// as a download.
  bool get isImage =>
      mimeType?.trim().toLowerCase().startsWith('image/') ?? false;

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
      mimeType: json['mimeType'] as String?,
      cloudinaryPublicId: json['cloudinaryPublicId'] as String?,
      size: (json['size'] as num?)?.toInt(),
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
