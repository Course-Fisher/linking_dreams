import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../auth/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';
import 'create_thread_screen.dart';

/// The course forum — a filterable, sortable, searchable list of threads with a
/// compose FAB. Reached from the course player ("Go to course").
class ForumScreen extends StatelessWidget {
  const ForumScreen({super.key, required this.courseId, this.courseTitle});

  final int courseId;
  final String? courseTitle;

  @override
  Widget build(BuildContext context) {
    final userId = locator<AuthCubit>().state.user?.id ?? '';
    return BlocProvider<ForumListCubit>(
      create: (_) =>
          locator<ForumListCubit>()..load(courseId, currentUserId: userId),
      child: _ForumView(courseId: courseId, courseTitle: courseTitle),
    );
  }
}

class _ForumView extends StatelessWidget {
  const _ForumView({required this.courseId, this.courseTitle});

  final int courseId;
  final String? courseTitle;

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
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Discussions',
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (courseTitle?.trim().isNotEmpty == true)
              Text(
                courseTitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCompose(context),
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ask'),
      ),
      body: Column(
        children: [
          const ForumFilterBar(),
          Divider(height: 0.5, color: colors.outlineVariant),
          Expanded(
            child: BlocBuilder<ForumListCubit, ForumListState>(
              builder: (context, state) {
                return switch (state.status) {
                  ForumListStatus.loading => const _ForumSkeleton(),
                  ForumListStatus.failure => RefreshIndicator(
                    onRefresh: context.read<ForumListCubit>().refresh,
                    child: AppErrorView(
                      failure: state.failure!,
                      onRetry: context.read<ForumListCubit>().retry,
                    ),
                  ),
                  ForumListStatus.success => _ThreadList(state: state),
                };
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openCompose(BuildContext context) async {
    final cubit = context.read<ForumListCubit>();
    final thread = await Navigator.of(context).push<ForumThreadModel>(
      MaterialPageRoute(
        builder: (_) => BlocProvider<ForumListCubit>.value(
          value: cubit,
          child: const CreateThreadScreen(),
        ),
      ),
    );
    if (thread != null && context.mounted) {
      context.pushNamed(
        AppRoutes.forumThread,
        pathParameters: {'id': '${thread.id}'},
        extra: thread,
      );
    }
  }
}

class _ThreadList extends StatelessWidget {
  const _ThreadList({required this.state});

  final ForumListState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ForumListCubit>();
    if (state.threads.isEmpty) {
      return RefreshIndicator(
        onRefresh: cubit.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.12),
            PremiumEmptyView(
              icon: Icons.forum_outlined,
              title: state.search.isNotEmpty
                  ? 'No matching discussions'
                  : 'No discussions yet',
              message: state.search.isNotEmpty
                  ? 'Try a different search or filter.'
                  : 'Be the first to start a discussion or ask a question.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: cubit.refresh,
      child: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.pixels >= n.metrics.maxScrollExtent - 300) {
                cubit.loadMore();
              }
              return false;
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: state.threads.length + (state.hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == state.threads.length) {
                  return const Padding(
                    padding: EdgeInsets.all(AppConstants.spacingMd),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final thread = state.threads[index];
                return ThreadCard(
                  thread: thread,
                  onTap: () async {
                    await context.pushNamed(
                      AppRoutes.forumThread,
                      pathParameters: {'id': '${thread.id}'},
                      extra: thread,
                    );
                    // Reflect votes/replies/deletes made on the detail screen.
                    if (context.mounted) cubit.refresh();
                  },
                  onVote: () => cubit.toggleVote(thread),
                );
              },
            ),
          ),
          if (state.isReloadingFilter)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
        ],
      ),
    );
  }
}

class _ForumSkeleton extends StatelessWidget {
  const _ForumSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: 6,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingMd,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ShimmerBox(width: 40, height: 44),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  ShimmerBox(width: 90, height: 16),
                  SizedBox(height: AppConstants.spacingSm),
                  ShimmerBox(width: double.infinity, height: 16),
                  SizedBox(height: AppConstants.spacingXs),
                  ShimmerBox(width: 200, height: 14),
                  SizedBox(height: AppConstants.spacingSm),
                  ShimmerBox(width: 140, height: 12),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
