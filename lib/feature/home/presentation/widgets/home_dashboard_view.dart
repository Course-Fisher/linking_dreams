import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/advertisement/index.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/notification/index.dart';
import 'package:course_fisher/feature/profile/cubit/profile_cubit.dart';
import 'package:course_fisher/feature/wishlist/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../screens/search_screen.dart';
import 'banner_carousel.dart';
import 'category_chip_list.dart';
import 'course_card.dart';
import 'course_rail.dart';
import 'featured_course_card.dart';

/// Premium Udemy-style Home dashboard: a gradient hero with greeting + search,
/// a banner carousel, category filter chips and the showcase rails
/// ("Recommended for you", "Popular in PTE", …) — the rails come from
/// `GET /courses/showcase`, named and ordered by the admin, and are re-fetched
/// whenever a category chip changes.
class HomeDashboardView extends StatelessWidget {
  /// The `placement: inline` slot, drawn between the rails.
  static const Widget _inlineAds = AdvertisementStrip(
    screen: AdScreen.home,
    placement: AdPlacement.inline,
  );

  const HomeDashboardView({super.key, required this.data});

  final HomeData data;

  void _openCourseDetail(BuildContext context, int courseId) {
    context.pushNamed(
      AppRoutes.courseDetail,
      pathParameters: {'id': '$courseId'},
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<HomeCubit>();
    final selectedCategoryId = context.select(
      (HomeCubit c) => c.state.selectedCategoryId,
    );
    final showcaseLoading = context.select(
      (HomeCubit c) => c.state.isShowcaseLoading,
    );

    return ListView(
      // Keep the drag available even when the dashboard is short enough not to
      // overflow (a sparse catalogue, a failed section), or the screen's
      // pull-to-refresh silently stops responding.
      physics: const AlwaysScrollableScrollPhysics(),
      // Content flows behind the floating nav pill; the MediaQuery bottom
      // padding (= pill height + safe area) lets the last item scroll clear.
      padding: EdgeInsets.only(
        bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        const SizedBox(height: AppConstants.spacingSm),
        FadeSlideIn(
          child: _WelcomeHeader(
            onEditInterests: () => context.pushNamed(AppRoutes.preferences),
          ),
        ),
        // The interests the student picked, right under "What do you want to
        // learn today?" — the showcase is built from them, so showing them is
        // how the feed explains itself. Tapping one scopes the rails to it.
        _InterestSection(
          data: data,
          selectedId: selectedCategoryId,
          onSelected: cubit.selectCategory,
        ),
        // Every gap on this screen is a *leading* gap owned by the thing
        // below it, and a section that can vanish owns its own. A gap written
        // as a sibling of a collapsible section outlives it: `/banners` is
        // empty in practice, so the spacing that used to sit here was drawn
        // above a `SizedBox.shrink()` every single time.
        switch (data.banners) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => Padding(
            padding: const EdgeInsets.only(top: AppConstants.spacingLg),
            child: BannerCarousel(banners: data),
          ),
          ResultFailure(:final failure) => Padding(
            padding: const EdgeInsets.only(top: AppConstants.spacingLg),
            child: SectionErrorView(
              failure: failure,
              onRetry: cubit.retryBanners,
            ),
          ),
        },
        // Paid placement shares the editorial banner's slot: both are
        // full-width promo strips on the same shell, and the Sponsored tag is
        // what tells them apart. `/banners` is empty in practice, so in the
        // normal case only one of the two ever draws — and because each now
        // carries its own leading gap, whichever draws is spaced correctly and
        // neither leaves one behind.
        const AdvertisementStrip(
          screen: AdScreen.home,
          placement: AdPlacement.top,
        ),
        // Safe as a sibling: the hero below always draws.
        const SizedBox(height: AppConstants.spacingLg),
        // Fixed marketing copy for the serif hero (Udemy's "Boost your value"
        // block) — edit these two strings to change the headline/subtitle.
        const FadeSlideIn(
          delay: Duration(milliseconds: 70),
          child: _HeroHeadline(
            title: 'Boost your value',
            subtitle: 'Level up your skills for today and tomorrow.',
          ),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        FadeSlideIn(
          delay: const Duration(milliseconds: 140),
          child: _SearchField(onTap: () => context.pushNamed(AppRoutes.search)),
        ),
        switch (data.categories) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppConstants.spacingLg),
              const SectionHeader(title: 'Categories'),
              const SizedBox(height: AppConstants.spacingMd),
              CategoryChipList(
                categories: data,
                selectedId: selectedCategoryId,
                // The chip is a server-side filter: "Popular in PTE" and "Top
                // courses in PTE" are built by the backend from `categoryId`.
                onSelected: cubit.selectCategory,
              ),
            ],
          ),
          ResultFailure(:final failure) => Padding(
            padding: const EdgeInsets.only(top: AppConstants.spacingLg),
            child: SectionErrorView(
              failure: failure,
              onRetry: cubit.retryCategories,
            ),
          ),
        },
        // The rails, as the backend sent them: its order, its titles. A rail
        // with nothing in it hides itself, header included — except when a
        // category is selected and *nothing* came back, where one line says so
        // under the chips instead of the page going silently short.
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: showcaseLoading ? 0.45 : 1,
          child: switch (data.showcase) {
            ResultFailure(:final failure) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppConstants.spacingLg),
                  child: SectionErrorView(
                    failure: failure,
                    onRetry: cubit.retryShowcase,
                  ),
                ),
                _inlineAds,
              ],
            ),
            Success(:final data) when data.isEmpty => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppConstants.spacingLg),
                  child: Text(
                    selectedCategoryId == null
                        ? 'No courses to show yet.'
                        : 'No courses in this category yet.',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
                _inlineAds,
              ],
            ),
            Success(:final data) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, rail) in data.rails
                    .where((rail) => data.coursesFor(rail).isNotEmpty)
                    .indexed) ...[
                  _ShowcaseRailSection(
                    rail: rail,
                    courses: data.coursesFor(rail),
                    categoryId: selectedCategoryId,
                    onCourseTap: (id) => _openCourseDetail(context, id),
                  ),
                  // `inline` ads sit between rails: after the first one, so
                  // the promo reads as part of the browse flow.
                  if (i == 0) _inlineAds,
                ],
              ],
            ),
          },
        ),
        // Closing slot. `placement` has three documented values and each needs
        // a home of its own: `adsFor` filters on exact placement, so a
        // `bottom`/`footer` ad with no strip to land in is fetched, kept, and
        // then drawn nowhere — a paid impression that never happens.
        const AdvertisementStrip(
          screen: AdScreen.home,
          placement: AdPlacement.bottom,
        ),
      ],
    );
  }
}

/// One showcase rail: the backend's title, "See all" into search (scoped to
/// the selected category, so it continues the same question), and the cards.
/// The `featured` rail is the one drawn with the large-photo card.
class _ShowcaseRailSection extends StatelessWidget {
  const _ShowcaseRailSection({
    required this.rail,
    required this.courses,
    required this.onCourseTap,
    this.categoryId,
  });

  final ShowcaseRail rail;
  final List<CourseModel> courses;
  final int? categoryId;
  final ValueChanged<int> onCourseTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppConstants.spacingLg),
        SectionHeader(
          title: rail.title,
          actionLabel: 'See all',
          onAction: () => context.pushNamed(
            AppRoutes.search,
            extra: SearchArgs(categoryId: categoryId),
          ),
        ),
        const SizedBox(height: AppConstants.spacingMd),
        CourseRail(
          itemCount: courses.length,
          itemBuilder: (context, index) {
            final course = courses[index];
            final overlay = WishlistHeartButton(course: course, size: 18);
            return rail.isFeatured
                ? FeaturedCourseCard(
                    course: course,
                    onTap: () => onCourseTap(course.id),
                    overlay: overlay,
                  )
                : CourseCard(
                    course: course,
                    onTap: () => onCourseTap(course.id),
                    overlay: overlay,
                  );
          },
        ),
      ],
    );
  }
}

/// The "Your interests" row, or nothing when the student has picked none.
///
/// Two sources, in order: the showcase payload's `interests[]` (id-only
/// entries named from `/categories`), then the preference ids this app itself
/// saved, read from [ProfileCubit]. The fallback exists because the chips are
/// the student's own answer to "what do you want to learn today?" — the app
/// has always known it, and a backend that doesn't echo `interests[]` back
/// shouldn't be able to make it disappear.
///
/// Owns its own leading gap: a sibling `SizedBox` would outlive the row on
/// every account that has no interests (CLAUDE.md §3b).
class _InterestSection extends StatelessWidget {
  const _InterestSection({
    required this.data,
    required this.selectedId,
    required this.onSelected,
  });

  final HomeData data;
  final int? selectedId;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final categories = data.categories.dataOrNull ?? const <CategoryModel>[];
    final fromShowcase =
        data.showcase.dataOrNull?.resolvedInterests(categories) ??
        const <CategoryModel>[];
    return BlocBuilder<ProfileCubit, ProfileState>(
      // The app-wide singleton, like the welcome header's [AuthCubit] — the
      // chips appear as soon as `/students/me/preferences` lands, without
      // this screen owning a provider for it.
      bloc: locator<ProfileCubit>(),
      builder: (context, profile) {
        final interests = fromShowcase.isNotEmpty
            ? fromShowcase
            : ShowcaseModel.interestsFromIds(profile.preferences, categories);
        if (interests.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: AppConstants.spacingMd),
          child: _InterestChips(
            interests: interests,
            selectedId: selectedId,
            onSelected: onSelected,
          ),
        );
      },
    );
  }
}

/// "Your interests" — the categories the student picked, as chips. A chip
/// whose category has a real id scopes the rails to it, exactly like the
/// category chips further down; one that arrived as a bare name is inert.
class _InterestChips extends StatelessWidget {
  const _InterestChips({
    required this.interests,
    required this.selectedId,
    required this.onSelected,
  });

  final List<CategoryModel> interests;
  final int? selectedId;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your interests',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Wrap(
          spacing: AppConstants.spacingSm,
          runSpacing: AppConstants.spacingSm,
          children: [
            for (final interest in interests)
              ChoiceChip(
                label: Text(interest.title),
                selected: interest.id != 0 && interest.id == selectedId,
                onSelected: interest.id == 0
                    ? null
                    : (_) => onSelected(interest.id),
                labelStyle: context.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
          ],
        ),
      ],
    );
  }
}

/// Udemy-style welcome header: an initials/photo avatar, a `Welcome, {name}`
/// greeting, a subtitle and an "Edit interest" link to the interests screen.
/// Reads the signed-in user reactively from the app-wide [AuthCubit].
class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({required this.onEditInterests});

  final VoidCallback onEditInterests;

  /// Uppercase initials from a full name, e.g. "Sandesh Shrestha" → "SS".
  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: locator<AuthCubit>(),
      builder: (context, state) {
        final user = state.user;
        final name = user?.name.trim() ?? '';
        final hasName = name.isNotEmpty;
        final initials = _initials(name);
        final imageUrl = user?.image;
        final hasImage = imageUrl != null && imageUrl.isNotEmpty;
        // Fixed, not the student's bio. "Your interests" sits directly
        // under this line and reads as its answer, so the question has to be
        // on screen for every account — a filled-in bio used to take the slot
        // and leave the chips answering nothing. The bio is on the Profile
        // tab, which the link below this one goes to.
        const subtitle = 'What do you want to learn today?';

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: colors.onSurface,
              backgroundImage: hasImage ? NetworkImage(imageUrl) : null,
              child: hasImage
                  ? null
                  : (initials.isNotEmpty
                        ? Text(
                            initials,
                            style: context.textTheme.titleMedium?.copyWith(
                              color: colors.surface,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : Icon(
                            Icons.person_rounded,
                            color: colors.surface,
                            size: 26,
                          )),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasName ? 'Welcome, $name' : 'Welcome back',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: onEditInterests,
                    child: Text(
                      'Edit interest',
                      style: context.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Unread badge + entry point to the notifications list. Renders
            // nothing for guests, who have no notifications.
            const NotificationBell(),
          ],
        );
      },
    );
  }
}

/// The large serif marketing headline + subtitle anchoring the hero, mirroring
/// Udemy's "Boost your value" block.
class _HeroHeadline extends StatelessWidget {
  const _HeroHeadline({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: context.textTheme.displaySmall?.copyWith(
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          subtitle,
          style: context.textTheme.bodyLarge?.copyWith(color: colors.onSurface),
        ),
      ],
    );
  }
}

/// Clean Udemy-style search entry: a white, bordered field with a search glyph.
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
                'Search for courses',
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
