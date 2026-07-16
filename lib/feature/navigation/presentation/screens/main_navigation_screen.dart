import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/index.dart';
import '../../../home/index.dart';
import '../../../wishlist/index.dart';

/// Hosts the bottom-nav tabs (Home / Explore / My Learning / Wishlist /
/// Profile) as a [StatefulShellRoute], so each tab keeps its own navigation
/// stack and scroll position when switching between them.
///
/// Provides two app-wide cubits here so tabs share state instead of refetching:
/// the [WishlistCubit] (heart state across every course card) and the
/// [HomeCubit] (the Home dashboard's data — categories included — reused by the
/// Explore tab so `/categories` is fetched once).
class MainNavigationScreen extends StatelessWidget {
  const MainNavigationScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    // Fetch the wishlist once for the signed-in user. `ensureLoaded` is a no-op
    // for guests (the cubit gates the `/wishlists` call on the auth state).
    final wishlistCubit = locator<WishlistCubit>()..ensureLoaded();
    // Load the Home dashboard once, up here, so the Home and Explore tabs read
    // the same categories (and everything else) without a duplicate fetch.
    final homeCubit = locator<HomeCubit>()..ensureLoaded();
    return MultiBlocProvider(
      providers: [
        BlocProvider<HomeCubit>.value(value: homeCubit),
        BlocProvider<WishlistCubit>.value(value: wishlistCubit),
      ],
      child: BlocListener<WishlistCubit, WishlistState>(
        listenWhen: (previous, current) =>
            previous.feedbackId != current.feedbackId,
        listener: (context, state) {
          final message = state.feedback;
          if (message != null) context.showSnackBar(message, isError: true);
        },
        child: Scaffold(
          body: navigationShell,
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: context.colors.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: NavigationBar(
              height: 68,
              elevation: 0,
              backgroundColor: context.colors.surface,
              indicatorColor: context.colors.primaryContainer,
              animationDuration: const Duration(milliseconds: 400),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: (index) => navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              ),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.explore_outlined),
                  selectedIcon: Icon(Icons.explore_rounded),
                  label: 'Explore',
                ),
                NavigationDestination(
                  icon: Icon(Icons.school_outlined),
                  selectedIcon: Icon(Icons.school_rounded),
                  label: 'My Learning',
                ),
                NavigationDestination(
                  icon: Icon(Icons.favorite_border_rounded),
                  selectedIcon: Icon(Icons.favorite_rounded),
                  label: 'Wishlist',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(Icons.person_rounded),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
