import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/feature/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

class CourseDetailScreen extends StatelessWidget {
  const CourseDetailScreen({super.key, required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<CourseDetailCubit>(
          create: (_) => locator<CourseDetailCubit>()..load(courseId),
        ),
        // The shared wishlist singleton, so the heart here stays in sync with
        // Home and the Wishlist tab even though this route sits outside the
        // bottom-nav shell.
        BlocProvider<WishlistCubit>.value(
          value: locator<WishlistCubit>()..ensureLoaded(),
        ),
      ],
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
      appBar: AppBar(
        actions: [
          BlocBuilder<CourseDetailCubit, CourseDetailState>(
            builder: (context, state) {
              final course = state.course;
              if (course == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(right: AppConstants.spacingSm),
                child: WishlistHeartButton(
                  course: course,
                  filledBackground: false,
                ),
              );
            },
          ),
        ],
      ),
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
        const SizedBox(height: AppConstants.spacingLg),
        _NavRow(
          icon: Icons.menu_book_outlined,
          label: 'Course content',
          onTap: () => context.pushNamed(
            AppRoutes.courseSections,
            pathParameters: {'courseId': '${course.id}'},
          ),
        ),
        _NavRow(
          icon: Icons.star_outline_rounded,
          label: 'Reviews',
          onTap: () => context.pushNamed(
            AppRoutes.courseReviews,
            pathParameters: {'courseId': '${course.id}'},
          ),
        ),
        _NavRow(
          icon: Icons.campaign_outlined,
          label: 'Announcements',
          onTap: () => context.pushNamed(
            AppRoutes.courseAnnouncements,
            pathParameters: {'courseId': '${course.id}'},
          ),
        ),
        _NavRow(
          icon: Icons.folder_outlined,
          label: 'Resources',
          onTap: () => context.pushNamed(
            AppRoutes.courseResources,
            pathParameters: {'courseId': '${course.id}'},
          ),
        ),
      ],
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: context.colors.onSurfaceVariant),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
