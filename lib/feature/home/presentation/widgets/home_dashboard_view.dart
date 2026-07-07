import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import 'banner_carousel.dart';
import 'category_chip_list.dart';
import 'course_card.dart';
import 'course_list_tile.dart';

/// Udemy-style Home dashboard: a search bar, banner carousel, category filter
/// chips, a "Recommended for you" rail and a "Popular courses" list — all
/// sourced from a single [HomeData] load.
class HomeDashboardView extends StatefulWidget {
  const HomeDashboardView({super.key, required this.data});

  final HomeData data;

  @override
  State<HomeDashboardView> createState() => _HomeDashboardViewState();
}

class _HomeDashboardViewState extends State<HomeDashboardView> {
  int? _selectedCategoryId;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final cubit = context.read<HomeCubit>();
    final popularList = data.popular.dataOrNull ?? const <CourseModel>[];
    final filteredPopular = _selectedCategoryId == null
        ? popularList
        : popularList
              .where((course) => course.category?.id == _selectedCategoryId)
              .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
      children: [
        const SizedBox(height: AppConstants.spacingSm),
        const _Greeting(),
        const SizedBox(height: AppConstants.spacingMd),
        const _SearchBar(),
        const SizedBox(height: AppConstants.spacingLg),
        switch (data.banners) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => BannerCarousel(banners: data),
          ResultFailure(:final failure) => SectionErrorView(
            failure: failure,
            onRetry: cubit.retryBanners,
          ),
        },
        const SizedBox(height: AppConstants.spacingLg),
        switch (data.categories) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => CategoryChipList(
            categories: data,
            selectedId: _selectedCategoryId,
            onSelected: (id) => setState(
              () =>
                  _selectedCategoryId = _selectedCategoryId == id ? null : id,
            ),
          ),
          ResultFailure(:final failure) => SectionErrorView(
            failure: failure,
            onRetry: cubit.retryCategories,
          ),
        },
        const SizedBox(height: AppConstants.spacingLg),
        const _SectionTitle('Recommended for you'),
        const SizedBox(height: AppConstants.spacingSm),
        switch (data.recommended) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => SizedBox(
            height: 232,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: data.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppConstants.spacingMd),
              itemBuilder: (context, index) => CourseCard(
                course: data[index],
                onTap: () => _openCourseDetail(context, data[index].id),
              ),
            ),
          ),
          ResultFailure(:final failure) => SectionErrorView(
            failure: failure,
            onRetry: cubit.retryRecommended,
          ),
        },
        const SizedBox(height: AppConstants.spacingLg),
        _SectionTitle(
          _selectedCategoryId == null
              ? 'Popular courses'
              : 'Courses in this category',
        ),
        const SizedBox(height: AppConstants.spacingXs),
        switch (data.popular) {
          ResultFailure(:final failure) => SectionErrorView(
            failure: failure,
            onRetry: cubit.retryPopular,
          ),
          Success() when filteredPopular.isEmpty => Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppConstants.spacingLg,
            ),
            child: Text(
              'No courses to show yet.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          Success() => Column(
            children: [
              for (final course in filteredPopular)
                CourseListTile(
                  course: course,
                  onTap: () => _openCourseDetail(context, course.id),
                ),
            ],
          ),
        },
      ],
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome back',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Text(
                'Keep learning',
                style: context.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          onPressed: () => context.showSnackBar('Notifications coming soon'),
          icon: const Icon(Icons.notifications_outlined),
        ),
      ],
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      borderRadius: BorderRadius.circular(AppConstants.radius * 2),
      onTap: () => context.pushNamed(AppRoutes.search),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppConstants.radius * 2),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(Icons.search, color: colors.onSurfaceVariant),
            const SizedBox(width: AppConstants.spacingSm),
            Text(
              'Search courses',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _openCourseDetail(BuildContext context, int courseId) {
  context.pushNamed(
    AppRoutes.courseDetail,
    pathParameters: {'id': '$courseId'},
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: context.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
