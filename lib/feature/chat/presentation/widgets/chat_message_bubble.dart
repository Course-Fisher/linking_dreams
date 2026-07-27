import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// One message row. Mine align right (pink), others left (neutral surface) with
/// an avatar + name. Long-press opens actions (reply / edit / delete / copy).
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.showHeader = true,
    this.onReply,
    this.onEdit,
    this.onDelete,
  });

  final ChatMessageModel message;
  final bool isMine;

  /// Whether to show the avatar + name row (hidden for consecutive messages
  /// from the same author).
  final bool showHeader;

  final VoidCallback? onReply;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final align = isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start;

    return Padding(
      padding: EdgeInsets.only(
        top: showHeader ? AppConstants.spacingSm : 2,
        left: AppConstants.spacingSm,
        right: AppConstants.spacingSm,
      ),
      child: Column(
        crossAxisAlignment: align,
        children: [
          if (showHeader && !isMine) _SenderRow(message: message),
          Row(
            mainAxisAlignment: isMine
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isMine) const SizedBox(width: 36),
              Flexible(
                child: GestureDetector(
                  onLongPress: message.isDeleted
                      ? null
                      : () => _showActions(context),
                  child: _Bubble(
                    message: message,
                    isMine: isMine,
                    colors: colors,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onReply != null)
                ListTile(
                  leading: const Icon(Icons.reply_rounded),
                  title: const Text('Reply'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onReply!();
                  },
                ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  Clipboard.setData(ClipboardData(text: message.body));
                  context.showSnackBar('Copied to clipboard');
                },
              ),
              if (isMine && onEdit != null)
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: const Text('Edit'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onEdit!();
                  },
                ),
              if (isMine && onDelete != null)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: context.colors.error,
                  ),
                  title: Text(
                    'Delete',
                    style: TextStyle(color: context.colors.error),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onDelete!();
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SenderRow extends StatelessWidget {
  const _SenderRow({required this.message});

  final ChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 36, bottom: 2),
      child: Row(
        children: [
          Text(
            message.senderName.isNotEmpty ? message.senderName : 'Member',
            style: context.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (message.isFromStaff) ...[
            const SizedBox(width: AppConstants.spacingXs),
            const _StaffBadge(),
          ],
        ],
      ),
    );
  }
}

class _StaffBadge extends StatelessWidget {
  const _StaffBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        'Instructor',
        style: context.textTheme.labelSmall?.copyWith(
          color: context.colors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.isMine,
    required this.colors,
  });

  final ChatMessageModel message;
  final bool isMine;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final bg = isMine ? colors.primary : colors.surfaceContainerHighest;
    final fg = isMine ? colors.onPrimary : colors.onSurface;
    final radius = Radius.circular(AppConstants.radius * 3);

    if (message.isDeleted) {
      return _Shell(
        bg: colors.surfaceContainerHighest.withValues(alpha: 0.5),
        radius: radius,
        isMine: isMine,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block_rounded, size: 14, color: colors.onSurfaceVariant),
            const SizedBox(width: AppConstants.spacingXs),
            Text(
              'Message deleted',
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      );
    }

    return _Shell(
      bg: bg,
      radius: radius,
      isMine: isMine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.isReply) _QuotedReply(message: message, isMine: isMine),
          Text(
            message.body,
            style: context.textTheme.bodyMedium?.copyWith(
              color: fg,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 3),
          _MetaRow(message: message, isMine: isMine),
        ],
      ),
    );
  }
}

class _Shell extends StatelessWidget {
  const _Shell({
    required this.child,
    required this.bg,
    required this.radius,
    required this.isMine,
  });

  final Widget child;
  final Color bg;
  final Radius radius;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingSm,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.only(
          topLeft: radius,
          topRight: radius,
          bottomLeft: Radius.circular(isMine ? radius.x : AppConstants.radius),
          bottomRight: Radius.circular(isMine ? AppConstants.radius : radius.x),
        ),
      ),
      child: child,
    );
  }
}

class _QuotedReply extends StatelessWidget {
  const _QuotedReply({required this.message, required this.isMine});

  final ChatMessageModel message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final onBubble = isMine ? colors.onPrimary : colors.onSurface;
    return Container(
      margin: const EdgeInsets.only(bottom: AppConstants.spacingXs),
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingSm,
        vertical: AppConstants.spacingXs,
      ),
      decoration: BoxDecoration(
        color: onBubble.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
        border: Border(
          left: BorderSide(color: onBubble.withValues(alpha: 0.5), width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((message.parentSenderName ?? '').isNotEmpty)
            Text(
              message.parentSenderName!,
              style: context.textTheme.labelSmall?.copyWith(
                color: onBubble.withValues(alpha: 0.9),
                fontWeight: FontWeight.w700,
              ),
            ),
          Text(
            message.parentBody ?? 'Replied message',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodySmall?.copyWith(
              color: onBubble.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.message, required this.isMine});

  final ChatMessageModel message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = (isMine ? colors.onPrimary : colors.onSurfaceVariant).withValues(
      alpha: 0.75,
    );
    final time = message.createdAt == null
        ? ''
        : DateFormat.jm().format(message.createdAt!.toLocal());
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (message.isEdited)
          Text(
            'edited · ',
            style: context.textTheme.labelSmall?.copyWith(color: fg),
          ),
        Text(time, style: context.textTheme.labelSmall?.copyWith(color: fg)),
      ],
    );
  }
}
