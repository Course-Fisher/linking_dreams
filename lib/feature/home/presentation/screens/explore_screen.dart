import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import 'search_screen.dart';

/// The Explore tab: a Udemy-style discovery surface. A tappable search entry up
/// top, a wrap of static "Top searches" keywords, and a "Browse categories"
/// list backed by the categories already fetched for the Home dashboard (the
/// shared [HomeCubit] provided above the navigation shell — no extra fetch).
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  /// Static top-search keywords. Placeholder until a trending-searches endpoint
  /// exists — swap this list for the API results when it lands.
  static const List<String> _topSearches = [
    'python',
    'excel',
    'java',
    'power bi',
    'digital marketing',
    'sql',
    'javascript',
    'aws',
    'ai',
    'sap',
    'react',
    'c#',
  ];

  void _openSearch(BuildContext context, {String? query, int? categoryId}) {
    context.pushNamed(
      AppRoutes.search,
      extra: SearchArgs(query: query, categoryId: categoryId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffoldWrapper(
      isScreenScrollable: true,
      extendBehindNavBar: true,
      // Browse-categories reads the shared HomeCubit, so refreshing here
      // reloads the same dashboard data Home pulls — one fetch, both tabs.
      onPullToRefresh: () => context.read<HomeCubit>().loadDashboard(),
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const SizedBox(height: AppConstants.spacingSm),
          FadeSlideIn(child: _SearchEntry(onTap: () => _openSearch(context))),
          const SizedBox(height: AppConstants.spacingLg),
          FadeSlideIn(
            delay: const Duration(milliseconds: 70),
            child: _TopSearches(
              keywords: _topSearches,
              onSelected: (keyword) => _openSearch(context, query: keyword),
            ),
          ),
          const SizedBox(height: AppConstants.spacingXl),
          FadeSlideIn(
            delay: const Duration(milliseconds: 140),
            child: _BrowseCategories(
              onSelected: (category) => _openSearch(
                context,
                query: category.title,
                categoryId: category.id,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean Udemy-style search entry: a filled, bordered field with a search glyph
/// that opens the full search screen.
class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: 13,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppConstants.radius),
          border: Border.all(color: context.colors.outlineVariant, width: 1.4),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: colors.onSurface, size: 22),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: Text(
                'Search',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Top searches" section — a wrap of tappable keyword pills.
class _TopSearches extends StatelessWidget {
  const _TopSearches({required this.keywords, required this.onSelected});

  final List<String> keywords;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Top searches'),
        const SizedBox(height: AppConstants.spacingMd),
        Wrap(
          spacing: AppConstants.spacingSm,
          runSpacing: AppConstants.spacingSm,
          children: [
            for (final keyword in keywords)
              _KeywordChip(label: keyword, onTap: () => onSelected(keyword)),
          ],
        ),
      ],
    );
  }
}

/// A white, fully-rounded pill for Udemy's top-search chips.
class _KeywordChip extends StatelessWidget {
  const _KeywordChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingSm,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: colors.outlineVariant, width: 1.4),
        ),
        child: Text(
          label,
          style: context.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
          ),
        ),
      ),
    );
  }
}

/// "Browse categories" section — the category list from the shared [HomeCubit].
/// Shows a shimmer while the dashboard is still loading, the rows on success,
/// and a retryable section error if the categories call failed.
class _BrowseCategories extends StatelessWidget {
  const _BrowseCategories({required this.onSelected});

  final ValueChanged<CategoryModel> onSelected;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeCubit, HomeState>(
      builder: (context, state) {
        final categories = state.data?.categories;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(title: 'Browse categories'),
            const SizedBox(height: AppConstants.spacingSm),
            switch (categories) {
              null => const _CategoriesSkeleton(),
              Success(:final data) when data.isEmpty => Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppConstants.spacingMd,
                ),
                child: Text(
                  'No categories to browse yet.',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              Success(:final data) => Column(
                children: [
                  for (final category in data)
                    _CategoryRow(
                      title: category.title,
                      onTap: () => onSelected(category),
                    ),
                ],
              ),
              ResultFailure(:final failure) => SectionErrorView(
                failure: failure,
                onRetry: context.read<HomeCubit>().retryCategories,
              ),
            },
          ],
        );
      },
    );
  }
}

/// A single tappable category row: title on the left, chevron on the right, with
/// a hairline divider — mirrors the Udemy "Browse categories" list.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: context.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: colors.onSurfaceVariant,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shimmer placeholder that mirrors the category rows while the dashboard loads.
class _CategoriesSkeleton extends StatelessWidget {
  const _CategoriesSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < 8; i++)
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppConstants.spacingMd,
            ),
            child: Row(
              children: [
                ShimmerBox(width: 160 + (i.isEven ? 40 : 0), height: 16),
                const Spacer(),
              ],
            ),
          ),
      ],
    );
  }
}
