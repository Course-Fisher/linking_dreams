import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/index.dart';
import '../../feature/index.dart';
import 'app_routes.dart';
import 'go_router_refresh_stream.dart';

abstract final class AppRouter {
  const AppRouter._();

  static final GoRouter router = GoRouter(
    initialLocation: AppRoutes.splashPath,
    debugLogDiagnostics: true,
    observers: [if (DebugTools.enabled) DebugTools.routeObserver],
    refreshListenable: Listenable.merge([
      GoRouterRefreshStream(locator<AuthCubit>().stream),
      locator<OnboardingGate>(),
      locator<PreferencesPromptGate>(),
    ]),
    redirect: _redirect,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.splashPath,
        name: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboardingPath,
        name: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.loginPath,
        name: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signupPath,
        name: AppRoutes.signup,
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPasswordPath,
        name: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.otpVerificationPath,
        name: AppRoutes.otpVerification,
        builder: (context, state) {
          final args = state.extra;
          if (args is! OtpVerificationArgs) return const _RouteErrorScreen();
          return OtpVerificationScreen(args: args);
        },
      ),
      GoRoute(
        path: AppRoutes.resetPasswordPath,
        name: AppRoutes.resetPassword,
        builder: (context, state) {
          final args = state.extra;
          if (args is! ResetPasswordArgs) return const _RouteErrorScreen();
          return ResetPasswordScreen(args: args);
        },
      ),
      GoRoute(
        path: AppRoutes.searchPath,
        name: AppRoutes.search,
        builder: (context, state) {
          final args = state.extra;
          return SearchScreen(args: args is SearchArgs ? args : null);
        },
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
          final sectionId = int.tryParse(
            state.pathParameters['sectionId'] ?? '',
          );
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
          final sectionId = int.tryParse(
            state.pathParameters['sectionId'] ?? '',
          );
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
      GoRoute(
        path: AppRoutes.instructorPath,
        name: AppRoutes.instructor,
        builder: (context, state) {
          final id = state.pathParameters['id'];
          if (id == null || id.isEmpty) return const _RouteErrorScreen();
          final seed = state.extra is InstructorModel
              ? state.extra as InstructorModel
              : null;
          return InstructorProfileScreen(instructorId: id, seed: seed);
        },
      ),
      GoRoute(
        path: AppRoutes.editProfilePath,
        name: AppRoutes.editProfile,
        builder: (context, state) => BlocProvider<ProfileCubit>.value(
          value: locator<ProfileCubit>()..ensureLoaded(),
          child: const EditProfileScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.preferencesPath,
        name: AppRoutes.preferences,
        builder: (context, state) => BlocProvider<ProfileCubit>.value(
          value: locator<ProfileCubit>()..ensureLoaded(),
          child: PreferencesScreen(
            onboarding: state.uri.queryParameters['onboarding'] == 'true',
          ),
        ),
      ),
      // Notifications live outside the tab shell: the bell, a push tap and the
      // Profile menu all push them on top of whatever tab is showing.
      GoRoute(
        path: AppRoutes.notificationsPath,
        name: AppRoutes.notifications,
        builder: (context, state) => BlocProvider<NotificationCubit>.value(
          value: locator<NotificationCubit>(),
          child: const NotificationsScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.notificationSettingsPath,
        name: AppRoutes.notificationSettings,
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.webViewPath,
        name: AppRoutes.webView,
        builder: (context, state) {
          final args = state.extra;
          if (args is! WebViewArgs) return const _RouteErrorScreen();
          return WebViewScreen(url: args.url, title: args.title);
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
                path: AppRoutes.explorePath,
                name: AppRoutes.explore,
                builder: (context, state) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.myLearningPath,
                name: AppRoutes.myLearning,
                builder: (context, state) => const MyLearningScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.wishlistPath,
                name: AppRoutes.wishlist,
                builder: (context, state) => const WishlistScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profilePath,
                name: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => _RouteErrorScreen(error: state.error),
  );

  static Future<String?> _redirect(
    BuildContext context,
    GoRouterState state,
  ) async {
    final auth = locator<AuthCubit>().state;
    final onboarding = locator<OnboardingGate>();
    final location = state.matchedLocation;
    final onSplash = location == AppRoutes.splashPath;
    final onOnboarding = location == AppRoutes.onboardingPath;
    final onAuthFlow = AppRoutes.authFlowPaths.contains(location);

    if (!onboarding.loaded) {
      return onSplash ? null : AppRoutes.splashPath;
    }

    if (location == AppRoutes.webViewPath) return null;

    if (auth.isGuest) {
      return (onSplash || onOnboarding) ? AppRoutes.homePath : null;
    }

    final token = await locator<AuthService>().readToken();
    final hasToken = token != null && token.isNotEmpty;

    if (hasToken) {
      if (locator<PreferencesPromptGate>().pending &&
          location != AppRoutes.preferencesPath) {
        return '${AppRoutes.preferencesPath}?onboarding=true';
      }
      return (onSplash || onOnboarding || onAuthFlow)
          ? AppRoutes.homePath
          : null;
    }

    if (!onboarding.completed) {
      return onOnboarding ? null : AppRoutes.onboardingPath;
    }
    if (!hasToken) {
      if (onOnboarding) {
        Future.delayed(Duration(seconds: 1));
        return AppRoutes.loginPath;
      }
      if (onAuthFlow) {
        Future.delayed(Duration(seconds: 1));
        return AppRoutes.loginPath;
      }
    }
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
