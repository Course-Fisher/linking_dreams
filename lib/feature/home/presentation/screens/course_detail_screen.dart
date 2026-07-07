import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:linking_dreams/feature/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

class CourseDetailScreen extends StatelessWidget {
  const CourseDetailScreen({super.key, required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<CourseDetailCubit>(
      create: (_) => locator<CourseDetailCubit>()..load(courseId),
      child: const _CourseDetailView(),
    );
  }
}

class _CourseDetailView extends StatelessWidget {
  const _CourseDetailView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CourseDetailCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(),
      isScreenScrollable: true,
      body: BlocBuilder<CourseDetailCubit, CourseDetailState>(
        builder: (context, state) {
          switch (state.status) {
            case CourseDetailStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case CourseDetailStatus.failure:
              return AppErrorView(failure: state.failure!, onRetry: cubit.retry);
            case CourseDetailStatus.success:
              return _CourseDetailBody(course: state.course!);
          }
        },
      ),
    );
  }
}

class _CourseDetailBody extends StatelessWidget {
  const _CourseDetailBody({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sections = course.sections ?? const <CourseSectionSummary>[];
    return ListView(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppConstants.radius),
            child: CourseThumbnail(url: course.thumbnail),
          ),
        ),
        const SizedBox(height: AppConstants.spacingMd),
        Row(
          children: [
            CourseLevelBadge(level: course.level),
            const SizedBox(width: AppConstants.spacingSm),
            CourseRatingChip(avgRating: course.avgRating),
          ],
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          course.title,
          style: context.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (course.teacher != null) ...[
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            'By ${course.teacher!.name}',
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: AppConstants.spacingSm),
        CoursePriceTag(course: course),
        const SizedBox(height: AppConstants.spacingLg),
        Text(
          'About this course',
          style: context.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Text(course.description, style: context.textTheme.bodyMedium),
        if (sections.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          Text(
            'Content',
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          for (final (index, section) in sections.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: colors.surfaceContainerHigh,
                child: Text(
                  '${index + 1}',
                  style: context.textTheme.labelSmall,
                ),
              ),
              title: Text(section.title),
            ),
        ],
      ],
    );
  }
}
