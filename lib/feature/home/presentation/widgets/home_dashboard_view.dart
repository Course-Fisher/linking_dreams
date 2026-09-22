import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/advertisement/index.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/notification/index.dart';
import 'package:course_fisher/feature/wishlist/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import 'banner_carousel.dart';
import 'category_chip_list.dart';
import 'course_card.dart';
import 'course_rail.dart';
import 'featured_course_card.dart';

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
                selectedId: _selectedCategoryId,
                onSelected: (id) => setState(
                  () => _selectedCategoryId = _selectedCategoryId == id
                      ? null
                      : id,
                ),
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
        // Mid-page slot: after the user has picked a category and before the
        // rails, where a promo reads as part of the browse flow rather than
        // an interruption to it.
        const AdvertisementStrip(
          screen: AdScreen.home,
          placement: AdPlacement.inline,
        ),
        // Recommended rail — hides itself entirely (header included) when
        // there's nothing to recommend.
        switch (data.recommended) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppConstants.spacingLg),
              SectionHeader(
                title: 'Recommended for you',
                actionLabel: 'See all',
                onAction: () => context.pushNamed(AppRoutes.search),
              ),
              const SizedBox(height: AppConstants.spacingMd),
              CourseRail(
                itemCount: data.length,
                itemBuilder: (context, index) {
                  final course = data[index];
                  return CourseCard(
                    course: course,
                    onTap: () => _openCourseDetail(course.id),
                    overlay: WishlistHeartButton(course: course, size: 18),
                  );
                },
              ),
            ],
          ),
          ResultFailure(:final failure) => Padding(
            padding: const EdgeInsets.only(top: AppConstants.spacingLg),
            child: SectionErrorView(
              failure: failure,
              onRetry: cubit.retryRecommended,
            ),
          ),
        },
        // Featured courses — large-photo rail of `isFeatured` courses. Hides
        // itself entirely when there are none.
        switch (data.featured) {
          Success(:final data) when data.isEmpty => const SizedBox.shrink(),
          Success(:final data) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppConstants.spacingLg),
              SectionHeader(
                title: 'Featured courses',
                actionLabel: 'See all',
                onAction: () => context.pushNamed(AppRoutes.search),
              ),
              const SizedBox(height: AppConstants.spacingMd),
              CourseRail(
                itemCount: data.length,
                itemBuilder: (context, index) {
                  final course = data[index];
                  return FeaturedCourseCard(
                    course: course,
                    onTap: () => _openCourseDetail(course.id),
                    overlay: WishlistHeartButton(course: course, size: 18),
                  );
                },
              ),
            ],
          ),
          ResultFailure(:final failure) => Padding(
            padding: const EdgeInsets.only(top: AppConstants.spacingLg),
            child: SectionErrorView(
              failure: failure,
              onRetry: cubit.retryFeatured,
            ),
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
        // One header-to-content gap, the same `spacingMd` every other section
        // uses. It was `spacingXs` plus a per-branch padding, which handed the
        // rail 12, the error card 4 and the empty line 28 — three different
        // answers to one question, and none of them the house measurement.
        const SizedBox(height: AppConstants.spacingMd),
        switch (data.popular) {
          ResultFailure(:final failure) => SectionErrorView(
            failure: failure,
            onRetry: cubit.retryPopular,
          ),
          Success() when filteredPopular.isEmpty => Padding(
            // Trailing only — the gap above is the header's, like everywhere
            // else. The section deliberately keeps its header here rather than
            // hiding: the category chips filter it, so "nothing matched" is an
            // answer and needs the heading to say which question it answers.
            padding: const EdgeInsets.only(bottom: AppConstants.spacingLg),
            child: Text(
              'No courses to show yet.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          // A rail, not a vertical list. As a Column this section grew with
          // the catalogue and pushed everything below it — the ad slot
          // included — past the end of the page. Every course section on Home
          // now scrolls sideways, so the page's own scroll stays short enough
          // to take in.
          Success() => CourseRail(
            itemCount: filteredPopular.length,
            itemBuilder: (context, index) {
              final course = filteredPopular[index];
              return CourseCard(
                course: course,
                onTap: () => _openCourseDetail(course.id),
                overlay: WishlistHeartButton(course: course, size: 18),
              );
            },
          ),
        },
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

/// Udemy-style welcome header: an initials/photo avatar, a `Welcome, {name}`
/// greeting, an occupation-style subtitle and a link to refine interests.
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
        final bio = user?.bio?.trim();
        final subtitle = (bio != null && bio.isNotEmpty)
            ? bio
            : 'What do you want to learn today?';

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
                      'Edit occupation and interests',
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
          border: Border.all(color: AppColors.courseBorder, width: 1.4),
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
