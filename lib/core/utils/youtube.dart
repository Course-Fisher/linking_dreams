/// YouTube and Google Drive video link helpers.
///
/// The course API serves lesson videos as YouTube watch links or Google Drive
/// share links, so the player has to cope with every shape they can arrive in.
library;

/// Extracts the video id from any common YouTube URL shape — `watch?v=`,
/// `youtu.be/`, `/embed/`, `/shorts/`, `/live/`. Returns null for anything that
/// isn't YouTube, so callers can fall back to opening the URL externally.
String? youtubeVideoId(String? url) {
  final uri = Uri.tryParse(url?.trim() ?? '');
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  if (!host.contains('youtube.') && !host.contains('youtu.be')) return null;

  if (host.contains('youtu.be')) {
    return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
  }
  final v = uri.queryParameters['v'];
  if (v != null && v.isNotEmpty) return v;

  const keys = {'embed', 'shorts', 'live', 'v'};
  final segments = uri.pathSegments;
  final index = segments.indexWhere(keys.contains);
  if (index != -1 && index + 1 < segments.length) return segments[index + 1];
  return null;
}

/// Returns true if [url] points to a YouTube video.
bool isYouTubeLink(String? url) => youtubeVideoId(url) != null;

/// Extracts the Google Drive file-ID from any common Drive URL shape:
///   - `drive.google.com/file/d/<id>/view`
///   - `drive.google.com/open?id=<id>`
///   - `drive.google.com/uc?id=<id>`
///
/// Returns null for anything that isn't a Drive file link.
String? googleDriveFileId(String? url) {
  final uri = Uri.tryParse(url?.trim() ?? '');
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  if (!host.contains('drive.google.com') && !host.contains('docs.google.com')) {
    return null;
  }
  // /file/d/<id>/view or /file/d/<id>
  final segments = uri.pathSegments;
  final idx = segments.indexOf('d');
  if (idx != -1 && idx + 1 < segments.length) return segments[idx + 1];
  // ?id=<id>
  final id = uri.queryParameters['id'];
  if (id != null && id.isNotEmpty) return id;
  return null;
}

/// Returns true if [url] points to a Google Drive file.
bool isDriveLink(String? url) => googleDriveFileId(url) != null;

/// Converts a Google Drive file link to its embeddable preview URL.
///
/// The preview URL works inside a WebView without sign-in for publicly-shared
/// files — the same URL Google uses in its own embedded player.
String? googleDriveEmbedUrl(String? url) {
  final id = googleDriveFileId(url);
  if (id == null) return null;
  return 'https://drive.google.com/file/d/$id/preview';
}
