import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
          // Let the tab bodies extend behind the floating pill; each screen's
          // SafeArea (via BaseScaffoldWrapper) still keeps content clear of it.
          extendBody: true,
          body: navigationShell,
          bottomNavigationBar: _FloatingNavBar(
            currentIndex: navigationShell.currentIndex,
            onSelect: (index) => navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            ),
          ),
        ),
      ),
    );
  }
}

/// Premium floating tab bar: a frosted-glass white stadium pill hovering above
/// the bottom edge — translucent surface + backdrop blur over the content
/// scrolling behind it, hairline border, soft shadow — icon-only, with a solid
/// pink bubble that slides under the active tab.
class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({required this.currentIndex, required this.onSelect});

  final int currentIndex;
  final ValueChanged<int> onSelect;

  /// Tab slots, in branch order (labels are semantics-only — no visible text).
  static const List<({IconData icon, IconData selectedIcon, String label})>
  _items = [
    (
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: 'Home',
    ),
    (
      icon: Icons.explore_outlined,
      selectedIcon: Icons.explore_rounded,
      label: 'Explore',
    ),
    (
      icon: Icons.play_circle_outline_rounded,
      selectedIcon: Icons.play_circle_rounded,
      label: 'My Learning',
    ),
    (
      icon: Icons.favorite_border_rounded,
      selectedIcon: Icons.favorite_rounded,
      label: 'Wishlist',
    ),
    (
      icon: Icons.account_circle_outlined,
      selectedIcon: Icons.account_circle_rounded,
      label: 'Profile',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spacingMd + AppConstants.spacingXs,
          0,
          AppConstants.spacingMd + AppConstants.spacingXs,
          AppConstants.spacingMd,
        ),
        child: DecoratedBox(
          // The shadow lives outside the clip so it isn't cut off by it.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            boxShadow: [
              BoxShadow(
                color: colors.onSurface.withValues(alpha: 0.12),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: BackdropFilter(
              // Frosted glass: blur whatever content scrolls behind the pill.
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                height: 60,
                padding: const EdgeInsets.all(AppConstants.spacingXs + 2),
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: colors.outlineVariant, width: 1),
                ),
                child: Stack(
                  children: [
                    // The active bubble slides between slots instead of
                    // blinking on/off per tab — one solid pink circle gliding
                    // under the icon row.
                    AnimatedAlign(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(
                        -1 + currentIndex * (2 / (_items.length - 1)),
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / _items.length,
                        child: Center(
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (index, item) in _items.indexed)
                          Expanded(
                            child: _NavItem(
                              icon: item.icon,
                              selectedIcon: item.selectedIcon,
                              label: item.label,
                              selected: index == currentIndex,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                onSelect(index);
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One icon slot in the pill: the active tab sits on the sliding pink bubble
/// with a white filled icon; inactive icons are muted grey outlines.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          // The bubble itself slides in the parent Stack; here the icon just
          // swaps outline → filled with a quick fade+scale pop.
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            switchInCurve: Curves.easeOutBack,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: animation, child: child),
            ),
            child: Icon(
              selected ? selectedIcon : icon,
              key: ValueKey<bool>(selected),
              size: 25,
              color: selected ? colors.onPrimary : colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
