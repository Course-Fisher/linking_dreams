import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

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
