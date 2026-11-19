import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'learn_file_row.dart';

class ModuleAnnouncementTile extends StatelessWidget {
  const ModuleAnnouncementTile({super.key, required this.announcement});

  final ModuleAnnouncementModel announcement;

  Future<void> _openLink(BuildContext context) async {
    final url = announcement.url;
    if (url == null) return;
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open the link", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final date = announcement.publishedAt;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            announcement.title,
            style: context.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (date != null) ...[
            const SizedBox(height: 2),
            Text(
              DateFormat.yMMMd().format(date.toLocal()),
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (announcement.content.trim().isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              stripHtml(announcement.content),
              style: context.textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
          ],
          // Pictures the teacher attached are part of the announcement, so
          // they're drawn in it; anything else is a file to open.
          for (final image in announcement.images) ...[
            const SizedBox(height: AppConstants.spacingSm),
            _InlineImage(file: image),
          ],
          if (announcement.downloads.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingSm),
            for (final file in announcement.downloads) LearnFileRow(file: file),
          ],
          if (announcement.url != null) ...[
            const SizedBox(height: AppConstants.spacingXs),
            InkWell(
              onTap: () => _openLink(context),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.link_rounded, size: 16, color: colors.primary),
                  const SizedBox(width: 4),
                  Text(
                    'Open link',
                    style: context.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// An attached picture at the card's full width, at its own aspect ratio.
/// Tapping opens it full-screen, zoomable — a schedule or a timetable is
/// rarely readable at card width.
class _InlineImage extends StatelessWidget {
  const _InlineImage({required this.file});

  final FileRef file;

  void _openFullScreen(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.network(
                    file.url,
                    fit: BoxFit.contain,
                    loadingBuilder: (_, child, progress) => progress == null
                        ? child
                        : const Center(child: CircularProgressIndicator()),
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white70,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      image: true,
      label: file.displayName,
      child: GestureDetector(
        onTap: () => _openFullScreen(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppConstants.radius),
          child: Image.network(
            file.url,
            width: double.infinity,
            fit: BoxFit.fitWidth,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : const ShimmerBox(width: double.infinity, height: 180),
            // A picture that won't load is still a file the student can open.
            errorBuilder: (_, _, _) => ColoredBox(
              color: colors.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.spacingSm,
                ),
                child: LearnFileRow(file: file),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
