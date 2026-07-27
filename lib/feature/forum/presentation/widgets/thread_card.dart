import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'forum_avatar.dart';
import 'forum_time.dart';
import 'forum_type_badge.dart';
import 'vote_control.dart';

/// A thread row in the forum list: a vote rail, the type/answered badges, the
/// title + body preview, and an author/meta footer. Tapping opens the thread.
class ThreadCard extends StatelessWidget {
  const ThreadCard({
    super.key,
    required this.thread,
    required this.onTap,
    required this.onVote,
  });

  final ForumThreadModel thread;
  final VoidCallback onTap;
  final VoidCallback onVote;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: colors.outlineVariant, width: 0.5),
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMd,
            vertical: AppConstants.spacingMd,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VoteControl(
                count: thread.voteCount,
                hasVoted: thread.hasVoted,
                onTap: onVote,
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(child: _Body(thread: thread)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.thread});

  final ForumThreadModel thread;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppConstants.spacingSm,
          runSpacing: AppConstants.spacingXs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ForumTypeBadge(type: thread.type, compact: true),
            if (thread.isAnswered) const ForumAnsweredBadge(compact: true),
            if (thread.isPinned)
              Icon(
                Icons.push_pin_rounded,
                size: 13,
                color: colors.onSurfaceVariant,
              ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingXs),
        Text(
          thread.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        if (thread.body.trim().isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            stripHtml(thread.body),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: AppConstants.spacingSm),
        _MetaRow(thread: thread),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.thread});

  final ForumThreadModel thread;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final metaStyle = context.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Row(
      children: [
        ForumAvatar(author: thread.author, size: 22),
        const SizedBox(width: AppConstants.spacingSm),
        Flexible(
          child: Text(
            thread.author.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: metaStyle?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        if (thread.author.isStaff) ...[
          const SizedBox(width: 4),
          Icon(Icons.verified_rounded, size: 13, color: colors.primary),
        ],
        Text('  ·  ${forumTimeAgo(thread.createdAt)}', style: metaStyle),
        const Spacer(),
        Icon(
          Icons.mode_comment_outlined,
          size: 14,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Text('${thread.replyCount}', style: metaStyle),
      ],
    );
  }
}
