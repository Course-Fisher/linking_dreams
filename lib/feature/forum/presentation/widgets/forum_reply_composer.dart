import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';

/// A clean, borderless filled pill for composer/search inputs — overrides the
/// theme's loud focused outline so focus reads as a subtle fill, not a ring.
final OutlineInputBorder kPillFieldBorder = OutlineInputBorder(
  borderRadius: BorderRadius.circular(AppConstants.radius * 4),
  borderSide: BorderSide.none,
);

/// The pinned reply box on the thread screen. Shows a reply/edit context chip
/// and posts through the [ForumThreadCubit].
class ForumReplyComposer extends StatefulWidget {
  const ForumReplyComposer({super.key});

  @override
  State<ForumReplyComposer> createState() => _ForumReplyComposerState();
}

class _ForumReplyComposerState extends State<ForumReplyComposer> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cubit = context.read<ForumThreadCubit>();
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    final ok = await cubit.submitReply(text);
    if (!ok && mounted) {
      _controller.text = text;
      context.showSnackBar('Could not post reply', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return BlocConsumer<ForumThreadCubit, ForumThreadState>(
      listenWhen: (p, c) => p.editingPost?.id != c.editingPost?.id,
      listener: (context, state) {
        if (state.editingPost != null) {
          _controller.text = state.editingPost!.body;
          _controller.selection = TextSelection.collapsed(
            offset: _controller.text.length,
          );
          _focusNode.requestFocus();
        }
      },
      builder: (context, state) {
        final context0 = state.editingPost != null
            ? 'Editing your reply'
            : state.replyingTo != null
            ? 'Replying to ${state.replyingTo!.author.displayName}'
            : null;
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(
              top: BorderSide(color: colors.outlineVariant, width: 0.5),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (context0 != null)
                  _ContextChip(
                    label: context0,
                    onCancel: context
                        .read<ForumThreadCubit>()
                        .cancelComposerAction,
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppConstants.spacingSm,
                    AppConstants.spacingXs,
                    AppConstants.spacingSm,
                    AppConstants.spacingSm,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          minLines: 1,
                          maxLines: 5,
                          textCapitalization: TextCapitalization.sentences,
                          style: context.textTheme.bodyMedium,
                          decoration: InputDecoration(
                            hintText: 'Write a reply…',
                            hintStyle: context.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                            filled: true,
                            fillColor: colors.surfaceContainerHighest,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppConstants.spacingMd,
                              vertical: AppConstants.spacingSm + 2,
                            ),
                            border: kPillFieldBorder,
                            enabledBorder: kPillFieldBorder,
                            focusedBorder: kPillFieldBorder,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppConstants.spacingSm),
                      _SendButton(isBusy: state.isPosting, onTap: _submit),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ContextChip extends StatelessWidget {
  const _ContextChip({required this.label, required this.onCancel});

  final String label;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        AppConstants.spacingSm,
        AppConstants.spacingSm,
        0,
      ),
      child: Row(
        children: [
          Icon(Icons.reply_rounded, size: 16, color: colors.primary),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.isBusy, required this.onTap});

  final bool isBusy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.primary,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: isBusy ? null : onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: isBusy
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onPrimary,
                  ),
                )
              : Icon(Icons.send_rounded, color: colors.onPrimary, size: 20),
        ),
      ),
    );
  }
}
