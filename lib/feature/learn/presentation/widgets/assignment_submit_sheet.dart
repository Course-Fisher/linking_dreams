import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// A bottom sheet to submit (or resubmit) an assignment with a notes/text entry
/// — a repo link, a doc URL, etc. File uploads aren't supported yet.
///
/// [onSubmit] performs the POST and returns whether it succeeded.
class AssignmentSubmitSheet extends StatefulWidget {
  const AssignmentSubmitSheet({
    super.key,
    required this.assignment,
    required this.initialNotes,
    required this.onSubmit,
  });

  final ModuleAssignmentModel assignment;
  final String initialNotes;
  final Future<bool> Function(String notes) onSubmit;

  static Future<void> show(
    BuildContext context, {
    required ModuleAssignmentModel assignment,
    required String initialNotes,
    required Future<bool> Function(String notes) onSubmit,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AssignmentSubmitSheet(
        assignment: assignment,
        initialNotes: initialNotes,
        onSubmit: onSubmit,
      ),
    );
  }

  @override
  State<AssignmentSubmitSheet> createState() => _AssignmentSubmitSheetState();
}

class _AssignmentSubmitSheetState extends State<AssignmentSubmitSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialNotes,
  );
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final notes = _controller.text.trim();
    if (notes.isEmpty) {
      context.showSnackBar(
        'Add a note or link before submitting',
        isError: true,
      );
      return;
    }
    setState(() => _submitting = true);
    final ok = await widget.onSubmit(notes);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      Navigator.of(context).pop();
      context.showSnackBar('Assignment submitted!');
    } else {
      context.showSnackBar(
        'Could not submit. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
        // Clears the keyboard *and* the gesture bar — `viewInsets` alone left
        // the Submit button under the home indicator.
        AppConstants.spacingLg + context.sheetBottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // No hand-rolled drag handle here: `bottomSheetThemeData` sets
          // `showDragHandle: true`, so the framework already draws one — a
          // second Container below it read as two handles, and only the
          // framework's is actually draggable.
          Text(
            widget.assignment.title,
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          CustomTextField(
            controller: _controller,
            labelText: 'Your submission',
            hintText: 'Link to your work, e.g. a repo or doc URL',
            maxLines: 4,
            enabled: !_submitting,
          ),
          const SizedBox(height: AppConstants.spacingMd),
          CustomButton(
            text: 'Submit',
            isLoading: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
