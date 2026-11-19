import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:course_fisher/feature/course/index.dart';

import '../../../../core/index.dart';

class LessonDetailScreen extends StatelessWidget {
  const LessonDetailScreen({
    super.key,
    required this.sectionId,
    required this.lessonId,
  });

  final int sectionId;
  final int lessonId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<LessonDetailCubit>(
      create: (_) => locator<LessonDetailCubit>()..load(sectionId, lessonId),
      child: const _LessonDetailView(),
    );
  }
}

class _LessonDetailView extends StatelessWidget {
  const _LessonDetailView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LessonDetailCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(),
      isScreenScrollable: true,
      onPullToRefresh: cubit.retry,
      body: BlocBuilder<LessonDetailCubit, LessonDetailState>(
        builder: (context, state) {
          switch (state.status) {
            case LessonDetailStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case LessonDetailStatus.failure:
              return AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              );
            case LessonDetailStatus.success:
              final lesson = state.lesson!;
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
                children: [
                  Text(
                    lesson.title,
                    style: context.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingLg),
                  if (lesson.isLocked)
                    _LockedNotice()
                  else ...[
                    if (lesson.videoUrl != null)
                      _VideoPlaceholder(
                        onTap: () =>
                            context.showSnackBar('Video playback coming soon'),
                      ),
                    if (lesson.content != null) ...[
                      const SizedBox(height: AppConstants.spacingLg),
                      Text(
                        lesson.content!,
                        style: context.textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ],
              );
          }
        },
      ),
    );
  }
}

class _VideoPlaceholder extends StatelessWidget {
  const _VideoPlaceholder({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppConstants.radius),
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(
            color: context.colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppConstants.radius),
          ),
          child: Icon(
            Icons.play_circle_fill,
            size: 56,
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _LockedNotice extends StatelessWidget {
  const _LockedNotice();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 32, color: colors.onSurfaceVariant),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            'Enroll in this course to unlock this lesson.',
            textAlign: TextAlign.center,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
