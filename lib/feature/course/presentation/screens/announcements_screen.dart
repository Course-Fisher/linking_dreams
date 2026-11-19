import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:course_fisher/feature/course/index.dart';

import '../../../../core/index.dart';

class AnnouncementsScreen extends StatelessWidget {
  const AnnouncementsScreen({super.key, required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<AnnouncementsCubit>(
      create: (_) => locator<AnnouncementsCubit>()..load(courseId),
      child: const _AnnouncementsView(),
    );
  }
}

class _AnnouncementsView extends StatelessWidget {
  const _AnnouncementsView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AnnouncementsCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Announcements')),
      isScreenScrollable: true,
      // `retry()` re-fetches with the course id the cubit already holds, which
      // is exactly what a refresh needs.
      onPullToRefresh: cubit.retry,
      body: BlocBuilder<AnnouncementsCubit, AnnouncementsState>(
        builder: (context, state) {
          switch (state.status) {
            case AnnouncementsStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case AnnouncementsStatus.failure:
              return AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              );
            case AnnouncementsStatus.success:
              if (state.announcements.isEmpty) {
                // Scrollable so the pull-to-refresh above still answers a drag
                // on an empty board — the state a student most wants to retry.
                return ScrollableStateBody(
                  child: Text(
                    'No announcements yet.',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: state.announcements.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppConstants.spacingMd),
                itemBuilder: (context, index) =>
                    AnnouncementTile(announcement: state.announcements[index]),
              );
          }
        },
      ),
    );
  }
}
