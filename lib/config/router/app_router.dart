import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../feature/course/index.dart';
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
      GoRoute(
        path: AppRoutes.courseSectionsPath,
        name: AppRoutes.courseSections,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          return SectionsScreen(courseId: courseId);
        },
      ),
      GoRoute(
        path: AppRoutes.sectionDetailPath,
        name: AppRoutes.sectionDetail,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          final sectionId = int.tryParse(state.pathParameters['sectionId'] ?? '');
          if (courseId == null || sectionId == null) {
            return const _RouteErrorScreen();
          }
          return SectionDetailScreen(courseId: courseId, sectionId: sectionId);
        },
      ),
      GoRoute(
        path: AppRoutes.lessonDetailPath,
        name: AppRoutes.lessonDetail,
        builder: (context, state) {
          final sectionId = int.tryParse(state.pathParameters['sectionId'] ?? '');
          final lessonId = int.tryParse(state.pathParameters['lessonId'] ?? '');
          if (sectionId == null || lessonId == null) {
            return const _RouteErrorScreen();
          }
          return LessonDetailScreen(sectionId: sectionId, lessonId: lessonId);
        },
      ),
      GoRoute(
        path: AppRoutes.courseReviewsPath,
        name: AppRoutes.courseReviews,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          return ReviewsScreen(courseId: courseId);
        },
      ),
      GoRoute(
        path: AppRoutes.courseAnnouncementsPath,
        name: AppRoutes.courseAnnouncements,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          return AnnouncementsScreen(courseId: courseId);
        },
      ),
      GoRoute(
        path: AppRoutes.courseResourcesPath,
        name: AppRoutes.courseResources,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          return ResourcesScreen(courseId: courseId);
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
