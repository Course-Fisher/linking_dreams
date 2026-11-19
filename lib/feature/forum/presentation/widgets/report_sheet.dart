import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

final OutlineInputBorder _detailsBorder = OutlineInputBorder(
  borderRadius: BorderRadius.circular(AppConstants.radius * 2),
  borderSide: BorderSide.none,
);

/// A bottom sheet that collects a report reason (+ optional details) and returns
/// the chosen [ForumReportReason], or null if dismissed.
class ReportSheet extends StatefulWidget {
  const ReportSheet({super.key, required this.subject});

  /// e.g. "thread" or "reply" — used in the copy.
  final String subject;

  static Future<(ForumReportReason, String)?> show(
    BuildContext context, {
    required String subject,
  }) {
    return showModalBottomSheet<(ForumReportReason, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      showDragHandle: true,
      // The wrapper reads the keyboard off the *sheet's* context. Reading it
      // off the caller's (as this did) never rebuilt the sheet when the
      // keyboard opened, so it stayed under it.
      builder: (_) => KeyboardAwareSheet(child: ReportSheet(subject: subject)),
    );
  }

  @override
  State<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<ReportSheet> {
  ForumReportReason? _reason;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      // Scrolls once the keyboard leaves less room than the reasons list.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spacingLg,
          0,
          AppConstants.spacingLg,
          AppConstants.spacingLg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Report ${widget.subject}',
              style: context.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            RadioGroup<ForumReportReason>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in ForumReportReason.values)
                    RadioListTile<ForumReportReason>(
                      value: r,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(r.label, style: context.textTheme.bodyMedium),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            TextField(
              controller: _details,
              maxLines: 3,
              maxLength: 1000,
              style: context.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: 'Add details (optional)',
                counterText: '',
                filled: true,
                fillColor: context.colors.surfaceContainerHighest,
                border: _detailsBorder,
                enabledBorder: _detailsBorder,
                focusedBorder: _detailsBorder,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            CustomButton(
              text: 'Submit report',
              onPressed: _reason == null
                  ? null
                  : () => Navigator.of(
                      context,
                    ).pop((_reason!, _details.text.trim())),
            ),
          ],
        ),
      ),
    );
  }
}
