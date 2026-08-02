import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/index.dart';
import '../../../auth/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// A single thread with its replies, voting, accepted answers and a reply box.
/// A [seed] thread (passed as route `extra` from the list) renders instantly
/// while the full detail loads.
class ForumThreadScreen extends StatelessWidget {
  const ForumThreadScreen({super.key, required this.threadId, this.seed});

  final int threadId;
  final ForumThreadModel? seed;

  @override
  Widget build(BuildContext context) {
    final userId = locator<AuthCubit>().state.user?.id ?? '';
    return BlocProvider<ForumThreadCubit>(
      create: (_) =>
          locator<ForumThreadCubit>()
            ..load(threadId, currentUserId: userId, seed: seed),
      child: const _ThreadDetailView(),
    );
  }
}

class _ThreadDetailView extends StatelessWidget {
  const _ThreadDetailView();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Thread',
          style: context.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: const [_ThreadOverflow()],
      ),
      body: BlocBuilder<ForumThreadCubit, ForumThreadState>(
        builder: (context, state) {
          if (state.status == ForumThreadStatus.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          final retry = context.read<ForumThreadCubit>().retry;
          if (state.status == ForumThreadStatus.failure) {
            return RefreshIndicator(
              onRefresh: retry,
              child: AppErrorView(failure: state.failure!, onRetry: retry),
            );
          }
          return Column(
            children: [
              // The indicator wraps the thread only, not the composer — a
              // drag while typing a reply shouldn't reload the thread out
              // from under the draft.
              Expanded(
                child: RefreshIndicator(
                  onRefresh: retry,
                  child: _Content(state: state),
                ),
              ),
              const ForumReplyComposer(),
            ],
          );
        },
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.state});

  final ForumThreadState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ForumThreadCubit>();
    final thread = state.thread!;
    final callbacks = ForumPostCallbacks(
      isMine: state.isMyPost,
      canAcceptAnswers: state.canAcceptAnswers,
      onVote: cubit.togglePostVote,
      onReply: cubit.startReply,
      onEdit: cubit.startEditPost,
      onDelete: (p) => _confirmDeletePost(context, cubit, p),
      onReport: (p) => _reportPost(context, cubit, p),
      onToggleAnswer: cubit.toggleAnswer,
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: AppConstants.spacingMd),
      children: [
        _ThreadHeader(thread: thread, onVote: cubit.toggleThreadVote),
        // A soft group separator between the question and the replies — calmer
        // than a hard rule.
        Container(height: 8, color: context.colors.surfaceContainerHighest),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spacingMd,
            AppConstants.spacingMd,
            AppConstants.spacingMd,
            AppConstants.spacingSm,
          ),
          child: Text(
            state.posts.isEmpty
                ? 'Replies'
                : '${thread.replyCount} ${thread.replyCount == 1 ? "reply" : "replies"}',
            style: context.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (state.posts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppConstants.spacingXl),
            child: Center(
              child: Text(
                'No replies yet — be the first to respond.',
                textAlign: TextAlign.center,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final post in state.posts)
            ForumPostTile(post: post, callbacks: callbacks),
      ],
    );
  }

  Future<void> _confirmDeletePost(
    BuildContext context,
    ForumThreadCubit cubit,
    ForumPostModel post,
  ) async {
    final ok = await _confirm(
      context,
      title: 'Delete reply?',
      message: 'This reply will be removed.',
    );
    if (!ok) return;
    final done = await cubit.deletePost(post);
    if (!done && context.mounted) {
      context.showSnackBar('Could not delete reply', isError: true);
    }
  }

  Future<void> _reportPost(
    BuildContext context,
    ForumThreadCubit cubit,
    ForumPostModel post,
  ) async {
    final result = await ReportSheet.show(context, subject: 'reply');
    if (result == null || !context.mounted) return;
    final ok = await cubit.reportPost(
      post,
      result.$1,
      details: result.$2.isEmpty ? null : result.$2,
    );
    if (context.mounted) {
      context.showSnackBar(
        ok ? 'Thanks — report submitted' : 'Could not submit report',
        isError: !ok,
      );
    }
  }
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({required this.thread, required this.onVote});

  final ForumThreadModel thread;
  final VoidCallback onVote;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        AppConstants.spacingSm,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ForumTypeBadge(type: thread.type),
              const SizedBox(width: AppConstants.spacingSm),
              if (thread.isAnswered) const ForumAnsweredBadge(),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            thread.title,
            style: context.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Row(
            children: [
              ForumAvatar(author: thread.author, size: 30),
              const SizedBox(width: AppConstants.spacingSm),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        thread.author.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (thread.author.isStaff) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.verified_rounded,
                        size: 14,
                        color: colors.primary,
                      ),
                    ],
                    const SizedBox(width: AppConstants.spacingSm),
                    Text(
                      forumTimeAgo(thread.createdAt),
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (thread.body.trim().isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              stripHtml(thread.body),
              style: context.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          VoteControl(
            count: thread.voteCount,
            hasVoted: thread.hasVoted,
            axis: Axis.horizontal,
            onTap: onVote,
          ),
        ],
      ),
    );
  }
}

class _ThreadOverflow extends StatelessWidget {
  const _ThreadOverflow();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ForumThreadCubit, ForumThreadState>(
      buildWhen: (p, c) =>
          p.thread?.id != c.thread?.id || p.isMyThread != c.isMyThread,
      builder: (context, state) {
        if (state.thread == null) return const SizedBox.shrink();
        final cubit = context.read<ForumThreadCubit>();
        return PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (value) async {
            switch (value) {
              case 'delete':
                final ok = await _confirm(
                  context,
                  title: 'Delete thread?',
                  message: 'This removes the thread and all its replies.',
                );
                if (!ok) return;
                final done = await cubit.deleteThread();
                if (done && context.mounted) {
                  context.pop();
                } else if (context.mounted) {
                  context.showSnackBar('Could not delete', isError: true);
                }
              case 'report':
                final result = await ReportSheet.show(
                  context,
                  subject: 'thread',
                );
                if (result == null || !context.mounted) return;
                final ok = await cubit.reportThread(
                  result.$1,
                  details: result.$2.isEmpty ? null : result.$2,
                );
                if (context.mounted) {
                  context.showSnackBar(
                    ok
                        ? 'Thanks — report submitted'
                        : 'Could not submit report',
                    isError: !ok,
                  );
                }
            }
          },
          itemBuilder: (context) => [
            if (state.isMyThread)
              const PopupMenuItem(value: 'delete', child: Text('Delete'))
            else
              const PopupMenuItem(value: 'report', child: Text('Report')),
          ],
        );
      },
    );
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text('Delete', style: TextStyle(color: context.colors.error)),
        ),
      ],
    ),
  );
  return result ?? false;
}
