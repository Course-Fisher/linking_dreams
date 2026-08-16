import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// Borderless filled field (no loud focus ring) for the compose form.
final OutlineInputBorder _fieldBorder = OutlineInputBorder(
  borderRadius: BorderRadius.circular(AppConstants.radius * 2),
  borderSide: BorderSide.none,
);

/// Compose a new thread. Presented over the forum list with the same
/// [ForumListCubit] in scope, so a created thread is prepended instantly. Pops
/// with the new [ForumThreadModel] so the caller can open it.
class CreateThreadScreen extends StatefulWidget {
  const CreateThreadScreen({super.key});

  @override
  State<CreateThreadScreen> createState() => _CreateThreadScreenState();
}

class _CreateThreadScreenState extends State<CreateThreadScreen> {
  ForumThreadType _type = ForumThreadType.question;
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  Future<void> _submit() async {
    if (!_valid || _submitting) return;
    setState(() => _submitting = true);
    final thread = await context.read<ForumListCubit>().createThread(
      type: _type,
      title: _title.text.trim(),
      body: _body.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (thread != null) {
      Navigator.of(context).pop(thread);
    } else {
      context.showSnackBar('Could not create thread', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'New post',
          style: context.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        children: [
          Text(
            'Type',
            style: context.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          _TypeSelector(
            selected: _type,
            onChanged: (t) => setState(() => _type = t),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 255,
            style: context.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: _type == ForumThreadType.question
                  ? 'What’s your question?'
                  : 'Give it a clear title',
              counterText: '',
              filled: true,
              fillColor: colors.surfaceContainerHighest,
              border: _fieldBorder,
              enabledBorder: _fieldBorder,
              focusedBorder: _fieldBorder,
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          TextField(
            controller: _body,
            textCapitalization: TextCapitalization.sentences,
            minLines: 5,
            maxLines: 12,
            style: context.textTheme.bodyMedium,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Add the details…',
              filled: true,
              fillColor: colors.surfaceContainerHighest,
              alignLabelWithHint: true,
              border: _fieldBorder,
              enabledBorder: _fieldBorder,
              focusedBorder: _fieldBorder,
            ),
          ),
        ],
      ),
      // Rides above the keyboard — a bare `bottomNavigationBar` is pinned to the
      // physical bottom of the scaffold and ends up underneath it, which made
      // "Post" untappable exactly when the form was filled in.
      bottomNavigationBar: KeyboardAwareFooter(
        showTopBorder: true,
        child: CustomButton(
          text: 'Post',
          isLoading: _submitting,
          onPressed: _valid ? _submit : null,
        ),
      ),
    );
  }
}

class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.selected, required this.onChanged});

  final ForumThreadType selected;
  final ValueChanged<ForumThreadType> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final t in ForumThreadType.values)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: t == ForumThreadType.values.last
                    ? 0
                    : AppConstants.spacingSm,
              ),
              child: _TypeOption(
                type: t,
                selected: t == selected,
                onTap: () => onChanged(t),
              ),
            ),
          ),
      ],
    );
  }
}

class _TypeOption extends StatelessWidget {
  const _TypeOption({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ForumThreadType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ForumTypeBadge.colorFor(context, type);
    return Material(
      color: selected ? accent.withValues(alpha: 0.12) : colors.surface,
      borderRadius: BorderRadius.circular(AppConstants.radius * 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConstants.radius * 2),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: AppConstants.spacingMd,
            horizontal: AppConstants.spacingSm,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppConstants.radius * 2),
            border: Border.all(
              color: selected ? accent : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                type.icon,
                size: 20,
                color: selected ? accent : colors.onSurfaceVariant,
              ),
              const SizedBox(height: AppConstants.spacingXs),
              Text(
                type.label,
                style: context.textTheme.labelMedium?.copyWith(
                  color: selected ? accent : colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
