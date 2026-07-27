import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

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
    return InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(AppConstants.radius),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingXs),
        child: Row(
          children: [
            Icon(Icons.attach_file_rounded, size: 16, color: colors.primary),
            const SizedBox(width: AppConstants.spacingXs),
            Expanded(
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
            Icon(Icons.open_in_new_rounded, size: 14, color: colors.primary),
          ],
        ),
      ),
    );
  }
}
