import 'package:url_launcher/url_launcher.dart';

import 'logger.dart';

/// Opens [rawUrl] in the device's default browser / external app.
///
/// Tolerant of scheme-less inputs (e.g. `example.com` → `https://example.com`)
/// and never throws — returns `false` if the URL is empty, unparseable or the
/// platform can't handle it, so callers can show a fallback message.
Future<bool> openExternalUrl(String? rawUrl) async {
  final value = rawUrl?.trim() ?? '';
  if (value.isEmpty) return false;

  final normalized = value.contains('://') ? value : 'https://$value';
  final uri = Uri.tryParse(normalized);
  if (uri == null) return false;

  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e, s) {
    AppLogger.e(
      'openExternalUrl failed for "$rawUrl"',
      error: e,
      stackTrace: s,
    );
    return false;
  }
}
