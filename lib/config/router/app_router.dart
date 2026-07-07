import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../feature/home/index.dart';
import '../../feature/navigation/index.dart';
import 'app_routes.dart';

abstract final class AppRouter {
  const AppRouter._();

  static final GoRouter router = GoRouter(
    initialLocation: AppRoutes.homePath,
    debugLogDiagnostics: true,
    observers: [if (DebugTools.enabled) DebugTools.routeObserver],
    redirect: _redirect,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.searchPath,
        name: AppRoutes.search,
        builder: (context, state) => const SearchScreen(),
      ),
      GoRoute(
        path: AppRoutes.courseDetailPath,
        name: AppRoutes.courseDetail,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) {
            return const _RouteErrorScreen();
          }
          return CourseDetailScreen(courseId: id);
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainNavigationScreen(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.homePath,
                name: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.myLearningPath,
                name: AppRoutes.myLearning,
                builder: (context, state) => const ComingSoonScreen(
                  title: 'My Learning',
                  icon: Icons.school_outlined,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.wishlistPath,
                name: AppRoutes.wishlist,
                builder: (context, state) => const ComingSoonScreen(
                  title: 'Wishlist',
                  icon: Icons.favorite_border_rounded,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profilePath,
                name: AppRoutes.profile,
                builder: (context, state) => const ComingSoonScreen(
                  title: 'Profile',
                  icon: Icons.person_outline_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => _RouteErrorScreen(error: state.error),
  );

  static String? _redirect(BuildContext context, GoRouterState state) {
    // Place auth / onboarding guards here, e.g.:
    // if (!isLoggedIn && !state.matchedLocation.startsWith('/auth')) return '/auth';
    return null;
  }
}

class _RouteErrorScreen extends StatelessWidget {
  const _RouteErrorScreen({this.error});

  final Exception? error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Not found')),
      body: Center(child: Text(error?.toString() ?? 'Page not found')),
    );
  }
}
