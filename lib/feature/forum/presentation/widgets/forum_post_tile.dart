import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';
import 'forum_avatar.dart';
import 'forum_time.dart';
import 'vote_control.dart';

/// Callbacks a post row needs. Kept in one object so the recursive reply tree
/// doesn't thread a dozen closures.
class ForumPostCallbacks {
  const ForumPostCallbacks({
    required this.isMine,
    required this.canAcceptAnswers,
    required this.onVote,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    required this.onReport,
    required this.onToggleAnswer,
  });

  final bool Function(ForumPostModel) isMine;
  final bool canAcceptAnswers;
  final void Function(ForumPostModel) onVote;
  final void Function(ForumPostModel) onReply;
  final void Function(ForumPostModel) onEdit;
  final void Function(ForumPostModel) onDelete;
  final void Function(ForumPostModel) onReport;
  final void Function(ForumPostModel) onToggleAnswer;
}

/// A reply and (at depth 0) its nested child replies. Accepted answers get a
/// green left rail + "Answer" chip so they read as resolved.
class ForumPostTile extends StatelessWidget {
  const ForumPostTile({
    super.key,
    required this.post,
    required this.callbacks,
    this.depth = 0,
  });

  final ForumPostModel post;
  final ForumPostCallbacks callbacks;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final answerColor = AppColors.successColor(context);
    final isAnswer = post.isAnswer;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: EdgeInsets.only(left: depth * AppConstants.spacingLg),
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMd,
            vertical: AppConstants.spacingSm,
          ),
          decoration: BoxDecoration(
            color: isAnswer ? answerColor.withValues(alpha: 0.06) : null,
            border: isAnswer
                ? Border(left: BorderSide(color: answerColor, width: 3))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ForumAvatar(author: post.author, size: 28),
                  const SizedBox(width: AppConstants.spacingSm),
                  Flexible(
                    child: Text(
                      post.author.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (post.author.isStaff) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.verified_rounded,
                      size: 14,
                      color: colors.primary,
                    ),
                  ],
                  const SizedBox(width: AppConstants.spacingSm),
                  Text(
                    forumTimeAgo(post.createdAt),
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (isAnswer) _AnswerChip(color: answerColor),
                ],
              ),
              const SizedBox(height: AppConstants.spacingXs),
              Padding(
                padding: const EdgeInsets.only(left: 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    post.isDeleted
                        ? Text(
                            'This reply was deleted',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          )
                        : Text(
                            stripHtml(post.body),
                            style: context.textTheme.bodyMedium?.copyWith(
                              height: 1.4,
                            ),
                          ),
                    if (!post.isDeleted) ...[
                      const SizedBox(height: AppConstants.spacingSm),
                      _Actions(
                        post: post,
                        callbacks: callbacks,
                        // Replies and accepting an answer apply to top-level
                        // posts only — nested replies just vote / overflow.
                        canReply: depth == 0,
                        canAccept: callbacks.canAcceptAnswers && depth == 0,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        for (final reply in post.replies)
          ForumPostTile(post: reply, callbacks: callbacks, depth: depth + 1),
      ],
    );
  }
}

class _AnswerChip extends StatelessWidget {
  const _AnswerChip({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.check_circle_rounded, size: 14, color: color),
        const SizedBox(width: 3),
        Text(
          'Answer',
          style: context.textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.post,
    required this.callbacks,
    required this.canReply,
    required this.canAccept,
  });

  final ForumPostModel post;
  final ForumPostCallbacks callbacks;
  final bool canReply;
  final bool canAccept;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mine = callbacks.isMine(post);
    // Wrap (not Row) so the vote pill + Reply/Accept + menu reflow instead of
    // overflowing on narrow screens or when several actions are visible.
    return Wrap(
      spacing: AppConstants.spacingXs,
      runSpacing: AppConstants.spacingXs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        VoteControl(
          count: post.voteCount,
          hasVoted: post.hasVoted,
          axis: Axis.horizontal,
          compact: true,
          onTap: () => callbacks.onVote(post),
        ),
        if (canReply)
          _ActionButton(
            icon: Icons.reply_rounded,
            label: 'Reply',
            color: colors.onSurfaceVariant,
            onTap: () => callbacks.onReply(post),
          ),
        if (canAccept)
          _ActionButton(
            icon: post.isAnswer
                ? Icons.check_circle_rounded
                : Icons.check_circle_outline_rounded,
            label: post.isAnswer ? 'Answer' : 'Accept',
            color: post.isAnswer
                ? AppColors.successColor(context)
                : colors.onSurfaceVariant,
            onTap: () => callbacks.onToggleAnswer(post),
          ),
        _OverflowMenu(post: post, callbacks: callbacks, mine: mine),
      ],
    );
  }
}

/// A compact, low-chrome text action (icon + label) used in the post footer.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppConstants.radius * 2),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingSm,
          vertical: 6,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: context.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverflowMenu extends StatelessWidget {
  const _OverflowMenu({
    required this.post,
    required this.callbacks,
    required this.mine,
  });

  final ForumPostModel post;
  final ForumPostCallbacks callbacks;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: Icon(
        Icons.more_horiz_rounded,
        size: 18,
        color: context.colors.onSurfaceVariant,
      ),
      tooltip: 'More',
      onSelected: (value) {
        switch (value) {
          case 'copy':
            Clipboard.setData(ClipboardData(text: post.body));
            context.showSnackBar('Copied to clipboard');
          case 'edit':
            callbacks.onEdit(post);
          case 'delete':
            callbacks.onDelete(post);
          case 'report':
            callbacks.onReport(post);
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'copy', child: Text('Copy')),
        if (mine) ...[
          const PopupMenuItem(value: 'edit', child: Text('Edit')),
          const PopupMenuItem(value: 'delete', child: Text('Delete')),
        ] else
          const PopupMenuItem(value: 'report', child: Text('Report')),
      ],
    );
  }
}
