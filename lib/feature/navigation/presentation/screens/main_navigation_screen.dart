import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/index.dart';
import '../../../auth/index.dart';
import '../../../wishlist/index.dart';

/// Hosts the bottom-nav tabs (Home / My Learning / Wishlist / Profile) as a
/// [StatefulShellRoute], so each tab keeps its own navigation stack and
/// scroll position when switching between them.
///
/// Provides the app-wide [WishlistCubit] here so every tab (and the course
/// cards within them) shares one wishlist state.
class MainNavigationScreen extends StatelessWidget {
  const MainNavigationScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    // Only fetch the wishlist for signed-in users — guests can't have one, and
    // firing it would just 401.
    final wishlistCubit = locator<WishlistCubit>();
    if (locator<AuthCubit>().state.isAuthenticated) {
      wishlistCubit.ensureLoaded();
    }
    return BlocProvider<WishlistCubit>.value(
      value: wishlistCubit,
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
