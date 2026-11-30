import 'package:flutter/material.dart';

import '../../core/extensions/context_extension.dart';
import '../../core/utils/html_text.dart';
import 'html_rich_text.dart';

/// A class description that may be long and may be HTML: a few lines of plain
/// text in place, and — when there's more than fits — "Read more", which
/// opens the whole thing, formatted, in a sheet.
class ExpandableHtmlDescription extends StatelessWidget {
  const ExpandableHtmlDescription({
    super.key,
    required this.html,
    this.title,
    this.maxLines = 3,
    this.style,
  });

  final String html;

  /// Heading of the full-description sheet (the class title, usually).
  final String? title;
  final int maxLines;
  final TextStyle? style;

  static void showFull(BuildContext context, {required String html, String? title}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.95,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.paddingOf(sheetContext).bottom,
          ),
          children: [
            if (title != null && title.trim().isNotEmpty) ...[
              Text(
                title,
                style: sheetContext.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
            ],
            HtmlRichText(
              html,
              style: sheetContext.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plain = stripHtml(html);
    if (plain.isEmpty) return const SizedBox.shrink();
    final textStyle = style ?? context.textTheme.bodySmall;
    final formatted = HtmlRichText.looksLikeHtml(html);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: plain, style: textStyle),
          maxLines: maxLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              plain,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: textStyle,
            ),
            // Formatting (bold, lists …) only shows in the full view, so offer
            // it for a formatted description even when it fits.
            if (overflows || (formatted && plain.contains('\n')))
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showFull(context, html: html, title: title),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 2),
                  child: Text(
                    'Read more',
                    style: context.textTheme.labelMedium?.copyWith(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
