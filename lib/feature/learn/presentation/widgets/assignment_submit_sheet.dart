import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// What the student is handing in: the written note plus any links and files.
/// The sheet refuses to submit when all three are empty.
class AssignmentDraft {
  const AssignmentDraft({
    this.notes = '',
    this.links = const [],
    this.files = const [],
  });

  final String notes;
  final List<String> links;
  final List<File> files;

  bool get isEmpty => notes.isEmpty && links.isEmpty && files.isEmpty;
}

/// A bottom sheet to submit (or resubmit) an assignment. The note box stays
/// — it's how most students answer — and alongside it they can attach links
/// and files: PDF, Word or an image, 10 MB each, matching what the backend's
/// multipart endpoint takes.
///
/// [onSubmit] performs the POST and returns whether it succeeded.
class AssignmentSubmitSheet extends StatefulWidget {
  const AssignmentSubmitSheet({
    super.key,
    required this.assignment,
    required this.initialNotes,
    this.initialLinks = const [],
    required this.onSubmit,
  });

  final ModuleAssignmentModel assignment;
  final String initialNotes;

  /// Links from the previous submission, so a resubmit starts from them.
  final List<String> initialLinks;
  final Future<bool> Function(AssignmentDraft draft) onSubmit;

  /// The backend's per-file ceiling.
  static const int maxFileBytes = 10 * 1024 * 1024;

  /// What the file picker offers: documents and images, nothing else.
  static const List<String> allowedExtensions = [
    'pdf',
    'doc',
    'docx',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
  ];

  static Future<void> show(
    BuildContext context, {
    required ModuleAssignmentModel assignment,
    required String initialNotes,
    List<String> initialLinks = const [],
    required Future<bool> Function(AssignmentDraft draft) onSubmit,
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
        initialLinks: initialLinks,
        onSubmit: onSubmit,
      ),
    );
  }

  @override
  State<AssignmentSubmitSheet> createState() => _AssignmentSubmitSheetState();
}

class _AssignmentSubmitSheetState extends State<AssignmentSubmitSheet> {
  late final TextEditingController _notes = TextEditingController(
    text: widget.initialNotes,
  );
  final TextEditingController _link = TextEditingController();
  late final List<String> _links = [...widget.initialLinks];
  final List<File> _files = [];
  bool _submitting = false;

  @override
  void dispose() {
    _notes.dispose();
    _link.dispose();
    super.dispose();
  }

  void _addLink() {
    final raw = _link.text.trim();
    if (raw.isEmpty) return;
    final normalized = raw.contains('://') ? raw : 'https://$raw';
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      context.showSnackBar('That doesn\'t look like a link', isError: true);
      return;
    }
    setState(() {
      if (!_links.contains(normalized)) _links.add(normalized);
      _link.clear();
    });
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: AssignmentSubmitSheet.allowedExtensions,
      allowMultiple: true,
    );
    if (result == null || !mounted) return;
    _addFiles([
      for (final f in result.files)
        if (f.path != null) File(f.path!),
    ]);
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    _addFiles([File(picked.path)]);
  }

  void _addFiles(List<File> files) {
    final tooBig = <String>[];
    setState(() {
      for (final file in files) {
        if (file.lengthSync() > AssignmentSubmitSheet.maxFileBytes) {
          tooBig.add(file.uri.pathSegments.last);
          continue;
        }
        if (!_files.any((f) => f.path == file.path)) _files.add(file);
      }
    });
    if (tooBig.isNotEmpty) {
      context.showSnackBar(
        '${tooBig.join(', ')} ${tooBig.length == 1 ? 'is' : 'are'} over '
        '10 MB and was skipped',
        isError: true,
      );
    }
  }

  void _showAttachPicker() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('PDF or Word document'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickDocument();
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Image from gallery'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickImage(ImageSource.camera);
              },
            ),
            const SizedBox(height: AppConstants.spacingSm),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    // A link typed but not yet added still counts — nobody should lose their
    // work to a missed "+" tap.
    if (_link.text.trim().isNotEmpty) _addLink();
    final draft = AssignmentDraft(
      notes: _notes.text.trim(),
      links: List.unmodifiable(_links),
      files: List.unmodifiable(_files),
    );
    if (draft.isEmpty) {
      context.showSnackBar(
        'Add a note, a link or a file before submitting',
        isError: true,
      );
      return;
    }
    setState(() => _submitting = true);
    final ok = await widget.onSubmit(draft);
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
    final colors = context.colors;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SingleChildScrollView(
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
            Text(
              widget.assignment.title,
              style: context.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            CustomTextField(
              controller: _notes,
              labelText: 'Your answer',
              hintText: 'Write your answer or notes here',
              maxLines: 4,
              enabled: !_submitting,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Links'),
            const SizedBox(height: AppConstants.spacingXs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CustomTextField(
                    controller: _link,
                    hintText: 'https://… (repo, doc, drive)',
                    keyboardType: TextInputType.url,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _addLink(),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSm),
                IconButton.filledTonal(
                  tooltip: 'Add link',
                  onPressed: _submitting ? null : _addLink,
                  icon: const Icon(Icons.add_link_rounded),
                ),
              ],
            ),
            for (final link in _links)
              _AttachmentRow(
                icon: Icons.link_rounded,
                label: link,
                onRemove: _submitting
                    ? null
                    : () => setState(() => _links.remove(link)),
              ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Files'),
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              'PDF, Word or image — up to 10 MB each.',
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            for (final file in _files)
              _AttachmentRow(
                icon: _iconFor(file),
                label: file.uri.pathSegments.last,
                onRemove: _submitting
                    ? null
                    : () => setState(() => _files.remove(file)),
              ),
            CustomButton.outlined(
              text: 'Attach a file',
              icon: const Icon(Icons.attach_file_rounded, size: 18),
              onPressed: _submitting ? null : _showAttachPicker,
            ),
            const SizedBox(height: AppConstants.spacingLg),
            CustomButton(
              text: 'Submit',
              isLoading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }

  static IconData _iconFor(File file) {
    final ext = file.path.split('.').last.toLowerCase();
    return switch (ext) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'doc' || 'docx' => Icons.description_outlined,
      _ => Icons.image_outlined,
    };
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: context.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
  );
}

/// One attached link or file, with a way to take it back off.
class _AttachmentRow extends StatelessWidget {
  const _AttachmentRow({
    required this.icon,
    required this.label,
    required this.onRemove,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingXs),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingSm + 2,
          vertical: AppConstants.spacingXs,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppConstants.radius),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: colors.primary),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodySmall,
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
