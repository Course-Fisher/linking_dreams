import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/feature/wishlist/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import 'banner_carousel.dart';
import 'category_chip_list.dart';
import 'course_card.dart';
import 'course_list_tile.dart';

/// Premium Udemy-style Home dashboard: a gradient hero with greeting + search,
/// a banner carousel, category filter chips, a "Recommended for you" rail and a
/// "Popular courses" list — all sourced from a single [HomeData] load.
class HomeDashboardView extends StatefulWidget {
  const HomeDashboardView({super.key, required this.data});

  final HomeData data;

  @override
  State<HomeDashboardView> createState() => _HomeDashboardViewState();
}

class _HomeDashboardViewState extends State<HomeDashboardView> {
  int? _selectedCategoryId;

  void _openCourseDetail(int courseId) {
    context.pushNamed(
      AppRoutes.courseDetail,
      pathParameters: {'id': '$courseId'},
    );
  }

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
        const _HomeHero(),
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
        SectionHeader(
          title: 'Recommended for you',
          actionLabel: 'See all',
          onAction: () => context.pushNamed(AppRoutes.search),
        ),
        const SizedBox(height: AppConstants.spacingMd),
        switch (data.recommended) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => SizedBox(
            height: 248,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: data.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppConstants.spacingMd),
              itemBuilder: (context, index) {
                final course = data[index];
                return CourseCard(
                  course: course,
                  onTap: () => _openCourseDetail(course.id),
                  overlay: WishlistHeartButton(course: course, size: 18),
                );
              },
            ),
          ),
          ResultFailure(:final failure) => SectionErrorView(
            failure: failure,
            onRetry: cubit.retryRecommended,
          ),
        },
        const SizedBox(height: AppConstants.spacingLg),
        SectionHeader(
          title: _selectedCategoryId == null
              ? 'Popular courses'
              : 'Courses in this category',
          actionLabel: 'See all',
          onAction: () => context.pushNamed(AppRoutes.search),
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
                  onTap: () => _openCourseDetail(course.id),
                  trailing: WishlistHeartButton(
                    course: course,
                    size: 20,
                    filledBackground: false,
                  ),
                ),
            ],
          ),
        },
      ],
    );
  }
}

/// Gradient hero panel: greeting, avatar, a notification bell and the search
/// entry point — the premium anchor at the top of Home.
class _HomeHero extends StatelessWidget {
  const _HomeHero();

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppConstants.radius + 12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary,
            Color.alphaBlend(
              Colors.black.withValues(alpha: 0.18),
              colors.primary,
            ),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.3),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.white.withValues(alpha: 0.22),
                child: const Icon(Icons.person_rounded, color: Colors.white),
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                    Text(
                      'Ready to learn?',
                      style: context.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              _BellButton(
                onTap: () =>
                    context.showSnackBar('Notifications coming soon'),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          _SearchField(onTap: () => context.pushNamed(AppRoutes.search)),
        ],
      ),
    );
  }
}

class _BellButton extends StatelessWidget {
  const _BellButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          shape: BoxShape.circle,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(Icons.notifications_outlined, color: Colors.white),
            Positioned(
              right: -1,
              top: -1,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: context.colors.error,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.primary, width: 1.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppConstants.radius + 4),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: colors.onSurfaceVariant),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: Text(
                'Search courses, topics, teachers',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(AppConstants.radius - 2),
              ),
              child: Icon(
                Icons.tune_rounded,
                size: 18,
                color: colors.onPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
