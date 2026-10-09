/// A certificate the student earned, from `GET /certificates`. Issued when a
/// course's last class ends. The file is a signed URL; [verifyUid] is what
/// `GET /certificates/verify/:uid` takes.
class CertificateModel {
  const CertificateModel({
    required this.id,
    this.courseId,
    this.courseTitle,
    this.studentName,
    this.verifyUid,
    this.fileUrl,
    this.issuedAt,
  });

  final int id;
  final int? courseId;
  final String? courseTitle;
  final String? studentName;
  final String? verifyUid;

  /// The PDF/image to open. Signed and time-limited — re-fetch, don't cache.
  final String? fileUrl;
  final DateTime? issuedAt;

  bool get hasFile => fileUrl != null && fileUrl!.trim().isNotEmpty;

  /// Whether the file is an image the app can draw inline (vs. a PDF to hand
  /// to the viewer).
  bool get isImage {
    final path = Uri.tryParse(fileUrl ?? '')?.path.toLowerCase() ?? '';
    return path.endsWith('.png') ||
        path.endsWith('.jpg') ||
        path.endsWith('.jpeg') ||
        path.endsWith('.webp');
  }

  static String? _text(Object? v) {
    final s = v?.toString().trim();
    return s == null || s.isEmpty ? null : s;
  }

  factory CertificateModel.fromJson(Map<String, dynamic> json) {
    final course = json['course'];
    final courseMap = course is Map<String, dynamic> ? course : null;
    final rawCourseId = json['courseId'] ?? courseMap?['id'];
    return CertificateModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      courseId: rawCourseId is num
          ? rawCourseId.toInt()
          : int.tryParse('$rawCourseId'),
      courseTitle: _text(json['courseTitle'] ?? courseMap?['title']),
      studentName: _text(json['studentName'] ?? json['name']),
      verifyUid: _text(
        json['uid'] ??
            json['certificateUid'] ??
            json['verificationId'] ??
            json['code'],
      ),
      fileUrl: _text(
        json['url'] ??
            json['fileUrl'] ??
            json['pdfUrl'] ??
            json['certificateUrl'] ??
            json['downloadUrl'] ??
            json['image'],
      ),
      issuedAt: DateTime.tryParse(
        (json['issuedAt'] ?? json['createdAt'])?.toString() ?? '',
      ),
    );
  }
}
