import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'file_download_button.dart';

/// A tappable attachment row (opens the file/link externally). Shared by notes
/// and assignments.
class LearnFileRow extends StatelessWidget {
  const LearnFileRow({super.key, required this.file});

  final FileRef file;

  Future<void> _open(BuildContext context) async {
    final opened = await openExternalUrl(file.url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open this file", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = file.sizeLabel;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => _open(context),
            borderRadius: BorderRadius.circular(AppConstants.radius),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppConstants.spacingXs,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.attach_file_rounded,
                    size: 16,
                    color: colors.primary,
                  ),
                  const SizedBox(width: AppConstants.spacingXs),
                  Flexible(
                    child: Text(
                      file.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (size != null) ...[
                    const SizedBox(width: AppConstants.spacingXs),
                    Text(
                      size,
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        // Tap the name to view; the button keeps a copy on the device.
        if (file.url.trim().isNotEmpty)
          FileDownloadButton(
            url: file.url,
            fileName: FileDownload.fileNameFor(file.url, name: file.name),
            mimeType: file.mimeType,
            size: 18,
          ),
      ],
    );
  }
}
