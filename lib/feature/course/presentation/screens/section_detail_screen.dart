import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/course/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

class SectionDetailScreen extends StatelessWidget {
  const SectionDetailScreen({
    super.key,
    required this.courseId,
    required this.sectionId,
  });

  final int courseId;
  final int sectionId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SectionDetailCubit>(
      create: (_) => locator<SectionDetailCubit>()..load(courseId, sectionId),
      child: _SectionDetailView(sectionId: sectionId),
    );
  }
}

class _SectionDetailView extends StatelessWidget {
  const _SectionDetailView({required this.sectionId});

  final int sectionId;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SectionDetailCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(),
      isScreenScrollable: true,
      onPullToRefresh: cubit.retry,
      body: BlocBuilder<SectionDetailCubit, SectionDetailState>(
        builder: (context, state) {
          switch (state.status) {
            case SectionDetailStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case SectionDetailStatus.failure:
              return AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              );
            case SectionDetailStatus.success:
              final section = state.section!;
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
                children: [
                  Text(
                    section.title,
                    style: context.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (section.description != null) ...[
                    const SizedBox(height: AppConstants.spacingSm),
                    Text(
                      section.description!,
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppConstants.spacingLg),
                  if (state.lessons.isEmpty)
                    Text(
                      'No lessons in this section yet.',
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    )
                  else
                    for (final lesson in state.lessons)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          lesson.isFreePreview
                              ? Icons.play_circle_outline
                              : Icons.lock_outline,
                          color: lesson.isFreePreview
                              ? context.colors.primary
                              : context.colors.onSurfaceVariant,
                        ),
                        title: Text(lesson.title),
                        subtitle: lesson.isFreePreview
                            ? const Text('Free preview')
                            : null,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.pushNamed(
                          AppRoutes.lessonDetail,
                          pathParameters: {
                            'sectionId': '$sectionId',
                            'lessonId': '${lesson.id}',
                          },
                        ),
                      ),
                ],
              );
          }
        },
      ),
    );
  }
}
