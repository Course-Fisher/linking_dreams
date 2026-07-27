import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'learn_file_row.dart';

class ModuleNoteTile extends StatelessWidget {
  const ModuleNoteTile({super.key, required this.note});

  final ModuleNoteModel note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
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
          Row(
            children: [
              Icon(
                Icons.sticky_note_2_outlined,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: AppConstants.spacingSm),
              Expanded(
                child: Text(
                  note.title,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (note.content.trim().isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              stripHtml(note.content),
              style: context.textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
          ],
          if (note.files.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingXs),
            for (final file in note.files) LearnFileRow(file: file),
          ],
        ],
      ),
    );
  }
}
