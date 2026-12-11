import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/extensions/context_extension.dart';
import '../../core/utils/url_launcher_util.dart';

/// Renders the HTML the dashboard's rich-text editor saves — `p`, `br`,
/// `strong`/`b`, `em`/`i`, `s`, `u`, `h1`–`h3`, `ul`/`ol`/`li`, `blockquote`,
/// `code`, `pre`, `hr`, `a` and `style="text-align:…"` — as styled text.
///
/// Older content is plain text with line breaks; anything without a tag is
/// shown as-is. Unknown tags are dropped and their text kept, so nothing ever
/// shows raw markup. The backend sanitises before saving, so there are no
/// scripts to worry about here.
class HtmlRichText extends StatefulWidget {
  const HtmlRichText(this.html, {super.key, this.style});

  final String html;

  /// Base text style; defaults to `bodyMedium`.
  final TextStyle? style;

  /// Whether [text] carries any markup at all.
  static bool looksLikeHtml(String text) =>
      RegExp(r'<\s*/?\s*[a-zA-Z][^>]*>').hasMatch(text);

  @override
  State<HtmlRichText> createState() => _HtmlRichTextState();
}

class _HtmlRichTextState extends State<HtmlRichText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final base = widget.style ?? context.textTheme.bodyMedium ?? const TextStyle();
    final text = widget.html.trim();
    if (!HtmlRichText.looksLikeHtml(text)) {
      return Text(_decodeEntities(text), style: base);
    }
    final blocks = _HtmlParser(
      text,
      base: base,
      textTheme: context.textTheme,
      colors: context.colors,
      onLink: (href) {
        final recognizer = TapGestureRecognizer()
          ..onTap = () => openExternalUrl(href);
        _recognizers.add(recognizer);
        return recognizer;
      },
    ).parse();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [for (final block in blocks) block.build(context)],
    );
  }
}

String _decodeEntities(String input) => input
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAll('&rsquo;', '’')
    .replaceAll('&lsquo;', '‘')
    .replaceAll('&rdquo;', '”')
    .replaceAll('&ldquo;', '“')
    .replaceAll('&mdash;', '—')
    .replaceAll('&ndash;', '–')
    .replaceAll('&hellip;', '…')
    .replaceAllMapped(
      RegExp(r'&#(x?)([0-9a-fA-F]+);'),
      (m) {
        final code = int.tryParse(m[2]!, radix: m[1]!.isEmpty ? 10 : 16);
        return code == null ? m[0]! : String.fromCharCode(code);
      },
    )
    .replaceAll('&amp;', '&');

enum _BlockKind { paragraph, heading, listItem, quote, pre, rule }

class _Block {
  _Block(this.kind, {this.level = 0, this.marker, this.align});

  final _BlockKind kind;

  /// Heading level, or list / quote nesting depth.
  final int level;
  final String? marker;
  final TextAlign? align;
  final List<InlineSpan> spans = [];

  bool get isEmpty =>
      spans.every((s) => s is TextSpan && (s.text ?? '').trim().isEmpty);

  Widget build(BuildContext context) {
    final colors = context.colors;
    if (kind == _BlockKind.rule) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Divider(height: 1),
      );
    }
    final rich = Text.rich(
      TextSpan(children: spans),
      textAlign: align ?? TextAlign.start,
    );
    switch (kind) {
      case _BlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: rich,
        );
      case _BlockKind.listItem:
        return Padding(
          padding: EdgeInsets.only(left: 6.0 + 16 * (level - 1), bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text(marker ?? '•', style: context.textTheme.bodyMedium),
              ),
              Expanded(child: rich),
            ],
          ),
        );
      case _BlockKind.quote:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: colors.outlineVariant, width: 3),
            ),
          ),
          child: rich,
        );
      case _BlockKind.pre:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: rich,
        );
      case _BlockKind.paragraph:
      case _BlockKind.rule:
        return Padding(padding: const EdgeInsets.only(bottom: 8), child: rich);
    }
  }
}

class _ListContext {
  _ListContext({required this.ordered});
  final bool ordered;
  int counter = 0;
}

/// A single forward pass over the markup: a style stack for inline tags and a
/// little block context (lists, quotes, pre) for the rest.
class _HtmlParser {
  _HtmlParser(
    this.html, {
    required this.base,
    required this.textTheme,
    required this.colors,
    required this.onLink,
  });

  final String html;
  final TextStyle base;
  final TextTheme textTheme;
  final ColorScheme colors;
  final GestureRecognizer Function(String href) onLink;

  final List<_Block> _blocks = [];
  _Block? _current;
  final List<_ListContext> _lists = [];
  int _quoteDepth = 0;
  bool _inPre = false;
  int? _heading;
  TextAlign? _align;

  int _bold = 0, _italic = 0, _underline = 0, _strike = 0, _code = 0;
  final List<String> _links = [];

  static final _token = RegExp(
    r'<!--.*?-->|<\s*(/?)\s*([a-zA-Z0-9]+)([^>]*)>|([^<]+)',
    dotAll: true,
  );

  List<_Block> parse() {
    for (final m in _token.allMatches(html)) {
      final text = m[4];
      if (text != null) {
        _text(text);
        continue;
      }
      final name = m[2]?.toLowerCase();
      if (name == null) continue; // comment
      final closing = m[1] == '/';
      final attrs = m[3] ?? '';
      closing ? _close(name) : _open(name, attrs);
    }
    _endBlock();
    return _blocks.where((b) => b.kind == _BlockKind.rule || !b.isEmpty).toList();
  }

  static TextAlign? _alignFrom(String attrs) {
    final m = RegExp(
      r'text-align\s*:\s*(left|right|center|justify)',
      caseSensitive: false,
    ).firstMatch(attrs);
    return switch (m?.group(1)?.toLowerCase()) {
      'center' => TextAlign.center,
      'right' => TextAlign.right,
      'justify' => TextAlign.justify,
      'left' => TextAlign.left,
      _ => null,
    };
  }

  void _startBlock(_BlockKind kind, {int level = 0, String? marker}) {
    _endBlock();
    _current = _Block(kind, level: level, marker: marker, align: _align);
  }

  void _endBlock() {
    final block = _current;
    if (block != null) _blocks.add(block);
    _current = null;
  }

  _Block _ensureBlock() {
    if (_current != null) return _current!;
    final kind = _inPre
        ? _BlockKind.pre
        : _heading != null
        ? _BlockKind.heading
        : _quoteDepth > 0
        ? _BlockKind.quote
        : _BlockKind.paragraph;
    _current = _Block(kind, level: _heading ?? _quoteDepth, align: _align);
    return _current!;
  }

  TextStyle _style() {
    var style = base;
    if (_heading != null) {
      final h = switch (_heading) {
        1 => textTheme.titleLarge,
        2 => textTheme.titleMedium,
        _ => textTheme.titleSmall,
      };
      style = style.merge(h).copyWith(fontWeight: FontWeight.w800);
    }
    if (_bold > 0) style = style.copyWith(fontWeight: FontWeight.w700);
    if (_italic > 0) style = style.copyWith(fontStyle: FontStyle.italic);
    final decorations = [
      if (_underline > 0 || _links.isNotEmpty) TextDecoration.underline,
      if (_strike > 0) TextDecoration.lineThrough,
    ];
    if (decorations.isNotEmpty) {
      style = style.copyWith(decoration: TextDecoration.combine(decorations));
    }
    if (_code > 0 || _inPre) {
      style = style.copyWith(
        fontFamily: 'monospace',
        backgroundColor: _inPre ? null : colors.surfaceContainerHighest,
      );
    }
    if (_quoteDepth > 0) style = style.copyWith(color: colors.onSurfaceVariant);
    if (_links.isNotEmpty) style = style.copyWith(color: colors.primary);
    return style;
  }

  void _text(String raw) {
    var text = _decodeEntities(raw);
    if (!_inPre) {
      text = text.replaceAll(RegExp(r'\s+'), ' ');
      // Whitespace between blocks (newlines in the source) isn't content.
      if (_current == null && text.trim().isEmpty) return;
      if (_current == null || _current!.isEmpty) text = text.trimLeft();
    }
    if (text.isEmpty) return;
    final block = _ensureBlock();
    block.spans.add(
      TextSpan(
        text: text,
        style: _style(),
        recognizer: _links.isNotEmpty && _links.last.isNotEmpty
            ? onLink(_links.last)
            : null,
      ),
    );
  }

  void _open(String name, String attrs) {
    switch (name) {
      case 'p':
      case 'div':
        _align = _alignFrom(attrs);
        _startBlock(
          _inPre
              ? _BlockKind.pre
              : _quoteDepth > 0
              ? _BlockKind.quote
              : _BlockKind.paragraph,
          level: _quoteDepth,
        );
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        _heading = int.parse(name.substring(1));
        _align = _alignFrom(attrs);
        _startBlock(_BlockKind.heading, level: _heading!);
      case 'br':
        final block = _ensureBlock();
        block.spans.add(TextSpan(text: '\n', style: _style()));
      case 'hr':
        _endBlock();
        _blocks.add(_Block(_BlockKind.rule));
      case 'ul':
        _endBlock();
        _lists.add(_ListContext(ordered: false));
      case 'ol':
        _endBlock();
        _lists.add(_ListContext(ordered: true));
      case 'li':
        final list = _lists.isEmpty ? null : _lists.last;
        final marker = list == null
            ? '•'
            : list.ordered
            ? '${++list.counter}.'
            : (_lists.length.isEven ? '◦' : '•');
        _align = _alignFrom(attrs);
        _startBlock(
          _BlockKind.listItem,
          level: _lists.isEmpty ? 1 : _lists.length,
          marker: marker,
        );
      case 'blockquote':
        _endBlock();
        _quoteDepth++;
      case 'pre':
        _endBlock();
        _inPre = true;
        _startBlock(_BlockKind.pre);
      case 'strong' || 'b':
        _bold++;
      case 'em' || 'i':
        _italic++;
      case 'u':
        _underline++;
      case 's' || 'strike' || 'del':
        _strike++;
      case 'code':
        _code++;
      case 'a':
        final href = RegExp(
          r'''href\s*=\s*["']([^"']+)["']''',
          caseSensitive: false,
        ).firstMatch(attrs)?.group(1);
        _links.add(href == null ? '' : _decodeEntities(href));
    }
  }

  void _close(String name) {
    switch (name) {
      case 'p' || 'div' || 'li':
        _endBlock();
        _align = null;
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        _endBlock();
        _heading = null;
        _align = null;
      case 'ul' || 'ol':
        _endBlock();
        if (_lists.isNotEmpty) _lists.removeLast();
      case 'blockquote':
        _endBlock();
        if (_quoteDepth > 0) _quoteDepth--;
      case 'pre':
        _endBlock();
        _inPre = false;
      case 'strong' || 'b':
        if (_bold > 0) _bold--;
      case 'em' || 'i':
        if (_italic > 0) _italic--;
      case 'u':
        if (_underline > 0) _underline--;
      case 's' || 'strike' || 'del':
        if (_strike > 0) _strike--;
      case 'code':
        if (_code > 0) _code--;
      case 'a':
        if (_links.isNotEmpty) _links.removeLast();
    }
  }
}
