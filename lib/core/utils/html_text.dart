/// Minimal HTML → plain-text helpers.
///
/// The course API returns rich-text fields as HTML (`description`,
/// `whatYouWillLearn`, `requirements`). The app has no HTML renderer, so these
/// turn that markup into the plain strings / bullet lists the UI already draws.
library;

final _tagPattern = RegExp(r'<[^>]*>');
final _listItemPattern = RegExp(
  r'<li[^>]*>(.*?)</li>',
  caseSensitive: false,
  dotAll: true,
);
// Tags that imply a line break once the markup is gone.
final _blockBreakPattern = RegExp(
  r'</(p|div|li|h[1-6]|tr)\s*>|<br\s*/?>',
  caseSensitive: false,
);
final _blankLinePattern = RegExp(r'\n{3,}');

/// Decodes the handful of entities that show up in this API's copy.
String _unescape(String input) => input
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&rsquo;', '’')
    .replaceAll('&mdash;', '—');

/// Strips HTML markup, turning block-level tags into line breaks. Returns the
/// input untouched when it contains no markup.
String stripHtml(String html) {
  // Entities still need decoding even when there are no tags left to strip
  // (e.g. an <li>'s inner text, which arrives here already tag-free).
  if (!html.contains('<')) return _unescape(html).trim();
  final withBreaks = html.replaceAll(_blockBreakPattern, '\n');
  final text = _unescape(withBreaks.replaceAll(_tagPattern, ''));
  return text
      .split('\n')
      .map((line) => line.trim())
      .join('\n')
      .replaceAll(_blankLinePattern, '\n\n')
      .trim();
}

/// Pulls the `<li>` items out of an HTML list into a clean list of strings.
/// Returns null when there are no list items, so callers can fall back.
List<String>? htmlListItems(String html) {
  final items = _listItemPattern
      .allMatches(html)
      .map((m) => stripHtml(m.group(1) ?? ''))
      .where((e) => e.isNotEmpty)
      .toList();
  return items.isEmpty ? null : items;
}
