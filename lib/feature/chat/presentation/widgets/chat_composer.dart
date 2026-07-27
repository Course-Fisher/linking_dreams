import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// Borderless filled pill so focus reads as a subtle fill, not a loud outline.
final OutlineInputBorder _chatPillBorder = OutlineInputBorder(
  borderRadius: BorderRadius.circular(AppConstants.radius * 4),
  borderSide: BorderSide.none,
);

/// The pinned bottom input: an optional reply/edit context chip, a growing text
/// field, and a send button. Reads/writes the [ChatCubit] directly.
class ChatComposer extends StatefulWidget {
  const ChatComposer({super.key});

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final cubit = context.read<ChatCubit>();
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    final ok = await cubit.send(text);
    if (!ok && mounted) {
      _controller.text = text; // restore so the user can retry
      context.showSnackBar('Could not send message', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return BlocConsumer<ChatCubit, ChatState>(
      listenWhen: (p, c) => p.editing?.id != c.editing?.id,
      listener: (context, state) {
        // Entering edit mode prefills the field; leaving it clears.
        if (state.editing != null) {
          _controller.text = state.editing!.body;
          _controller.selection = TextSelection.collapsed(
            offset: _controller.text.length,
          );
          _focusNode.requestFocus();
        }
      },
      builder: (context, state) {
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
                if (state.replyingTo != null || state.editing != null)
                  _ContextChip(state: state),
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
                          maxLength: 4000,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.newline,
                          style: context.textTheme.bodyMedium,
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: 'Message…',
                            hintStyle: context.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                            filled: true,
                            fillColor: colors.surfaceContainerHighest,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppConstants.spacingMd,
                              vertical: AppConstants.spacingSm + 2,
                            ),
                            border: _chatPillBorder,
                            enabledBorder: _chatPillBorder,
                            focusedBorder: _chatPillBorder,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppConstants.spacingSm),
                      _SendButton(isSending: state.isSending, onTap: _send),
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
  const _ContextChip({required this.state});

  final ChatState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bool isEdit = state.editing != null;
    final ChatMessageModel? target = state.editing ?? state.replyingTo;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        AppConstants.spacingSm,
        AppConstants.spacingSm,
        0,
      ),
      child: Row(
        children: [
          Icon(
            isEdit ? Icons.edit_rounded : Icons.reply_rounded,
            size: 16,
            color: colors.primary,
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEdit
                      ? 'Editing message'
                      : 'Replying to ${_replyName(target)}',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  target?.body ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => context.read<ChatCubit>().cancelComposerAction(),
          ),
        ],
      ),
    );
  }

  String _replyName(ChatMessageModel? m) {
    final name = m?.senderName ?? '';
    return name.isNotEmpty ? name : 'message';
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.isSending, required this.onTap});

  final bool isSending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.primary,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: isSending ? null : onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: isSending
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
