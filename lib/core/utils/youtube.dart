/// YouTube link helpers.
///
/// The course API serves lesson videos as ordinary YouTube watch links, so the
/// player has to cope with every shape one can arrive in.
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
