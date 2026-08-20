import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/auth/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../widgets/index.dart';

/// The Wishlist tab. Login-only: guests see a sign-in gate. For signed-in
/// users it reads the app-wide [WishlistCubit] (provided by the navigation
/// shell) so hearts stay in sync with the rest of the app.
class WishlistScreen extends StatelessWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: locator<AuthCubit>(),
      builder: (context, auth) {
        if (!auth.isAuthenticated) {
          return const BaseScaffoldWrapper(
            extendBehindNavBar: true,
            body: LoginRequiredView(
              icon: Icons.favorite_border_rounded,
              title: 'Save your favourites',
              message:
                  'Log in to add courses to your wishlist and pick up where you left off.',
            ),
          );
        }
        return const _WishlistView();
      },
    );
  }
}

class _WishlistView extends StatelessWidget {
  const _WishlistView();

  /// A stable key per visual state so the switcher cross-fades skeleton →
  /// empty → grid without re-animating on every wishlist mutation.
  String _bodyKey(WishlistState state) {
    switch (state.status) {
      case WishlistStatus.initial:
      case WishlistStatus.loading:
        return 'loading';
      case WishlistStatus.failure:
        return 'failure';
      case WishlistStatus.success:
        return state.items.isEmpty ? 'empty' : 'content';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WishlistCubit>();
    return BaseScaffoldWrapper(
      onPullToRefresh: cubit.load,
      extendBehindNavBar: true,
      body: BlocBuilder<WishlistCubit, WishlistState>(
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppConstants.spacingMd),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Wishlist',
                          style: context.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppConstants.spacingXs),
                        Text(
                          'Courses you\'re saving for later',
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state.status == WishlistStatus.success &&
                      state.items.isNotEmpty)
                    _CountPill(count: state.items.length),
                ],
              ),
              const SizedBox(height: AppConstants.spacingLg),
              Expanded(
                child: AnimatedContentSwitcher(
                  expand: true,
                  child: KeyedSubtree(
                    key: ValueKey(_bodyKey(state)),
                    child: _WishlistBody(state: state, cubit: cubit),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WishlistBody extends StatelessWidget {
  const _WishlistBody({required this.state, required this.cubit});

  final WishlistState state;
  final WishlistCubit cubit;

  @override
  Widget build(BuildContext context) {
    switch (state.status) {
      case WishlistStatus.initial:
      case WishlistStatus.loading:
        return const _WishlistGrid.skeleton();
      case WishlistStatus.failure:
        return AppErrorView(failure: state.failure!, onRetry: cubit.load);
      case WishlistStatus.success:
        if (state.items.isEmpty) {
          return PremiumEmptyView(
            icon: Icons.favorite_rounded,
            title: 'Your wishlist is empty',
            message:
                'Tap the heart on any course to save it here and come back later.',
            actionLabel: 'Browse courses',
            onAction: () => context.goNamed(AppRoutes.home),
          );
        }
        return _WishlistGrid(
          children: [
            for (final item in state.items)
              WishlistCourseCard(
                course: item.course,
                onTap: () => context.pushNamed(
                  AppRoutes.courseDetail,
                  pathParameters: {'id': '${item.course.id}'},
                ),
              ),
          ],
        );
    }
  }
}

class _WishlistGrid extends StatelessWidget {
  const _WishlistGrid({required this.children}) : isSkeleton = false;
  const _WishlistGrid.skeleton() : children = const [], isSkeleton = true;

  final List<Widget> children;
  final bool isSkeleton;

  @override
  Widget build(BuildContext context) {
    final items = isSkeleton
        ? List.generate(6, (_) => const ShimmerBox(height: 210))
        : children;
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: AppConstants.spacingMd,
      mainAxisSpacing: AppConstants.spacingMd,
      // Tuned to the tallest tile: thumbnail, two-line title, schedule
      // pill, rating and price.
      childAspectRatio: 0.60,
      padding: EdgeInsets.only(
        bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      children: items,
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count saved',
        style: context.textTheme.labelMedium?.copyWith(
          color: colors.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
