import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:linking_dreams/feature/course/index.dart';

import '../../../../config/index.dart';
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
      body: BlocBuilder<AnnouncementsCubit, AnnouncementsState>(
        builder: (context, state) {
          switch (state.status) {
            case AnnouncementsStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case AnnouncementsStatus.failure:
              return AppErrorView(failure: state.failure!, onRetry: cubit.retry);
            case AnnouncementsStatus.success:
              if (state.announcements.isEmpty) {
                return Center(
                  child: Text(
                    'No announcements yet.',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return ListView.separated(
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
