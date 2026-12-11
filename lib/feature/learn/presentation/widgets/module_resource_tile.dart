import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'file_download_button.dart';
import 'learn_file_row.dart';

class ModuleResourceTile extends StatelessWidget {
  const ModuleResourceTile({super.key, required this.resource});

  final ModuleResourceModel resource;

  Future<void> _open(BuildContext context) async {
    final url = resource.primaryUrl;
    if (url == null) {
      context.showSnackBar('This resource is unavailable');
      return;
    }
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open this resource", isError: true);
    }
  }

  /// The file this resource carries, when it's an upload rather than a link.
  FileRef? get _downloadable {
    for (final f in resource.files) {
      if (f.url.trim().isNotEmpty) return f;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(
                          AppConstants.radius,
                        ),
                      ),
                      child: Icon(
                        resource.icon,
                        size: 20,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: AppConstants.spacingMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            resource.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            resource.type.toUpperCase(),
                            style: context.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppConstants.spacingSm),
                    // An uploaded file can be kept on the device; a plain link
                    // (a website, a video page) only opens.
                    if (_downloadable case final file?)
                      FileDownloadButton(
                        url: file.url,
                        fileName: FileDownload.fileNameFor(
                          file.url,
                          name: file.name ?? resource.title,
                        ),
                        mimeType: file.mimeType,
                      )
                    else
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 18,
                        color: colors.primary,
                      ),
                  ],
                ),
                // Further attachments, each with its own download.
                if (resource.files.length > 1) ...[
                  const SizedBox(height: AppConstants.spacingSm),
                  for (final file in resource.files.skip(1))
                    LearnFileRow(file: file),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
