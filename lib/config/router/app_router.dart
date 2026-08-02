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

  /// Shared route observer so screens can react to being covered/revealed by
  /// another route (e.g. the chat screen pauses its poll when it's not on top).
  static final RouteObserver<ModalRoute<void>> routeObserver =
      RouteObserver<ModalRoute<void>>();

  static final GoRouter router = GoRouter(
    initialLocation: AppRoutes.splashPath,
    debugLogDiagnostics: true,
    observers: [
      routeObserver,
      if (DebugTools.enabled) DebugTools.routeObserver,
    ],
    // Re-run [_redirect] whenever the session state — or one of the gates —
    // changes.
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
        path: AppRoutes.learnPath,
        name: AppRoutes.learn,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          // Optional course title passed via `extra` so the app bar reads right
          // before any data loads.
          final title = state.extra is String ? state.extra as String : null;
          return LearnScreen(courseId: courseId, courseTitle: title);
        },
      ),
      GoRoute(
        path: AppRoutes.courseChatPath,
        name: AppRoutes.courseChat,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          final title = state.extra is String ? state.extra as String : null;
          return ChatScreen(courseId: courseId, courseTitle: title);
        },
      ),
      GoRoute(
        path: AppRoutes.courseForumPath,
        name: AppRoutes.courseForum,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          final title = state.extra is String ? state.extra as String : null;
          return ForumScreen(courseId: courseId, courseTitle: title);
        },
      ),
      GoRoute(
        path: AppRoutes.forumThreadPath,
        name: AppRoutes.forumThread,
        builder: (context, state) {
          final threadId = int.tryParse(state.pathParameters['id'] ?? '');
          if (threadId == null) return const _RouteErrorScreen();
          // A thread summary may ride in via `extra` to render instantly.
          final seed = state.extra is ForumThreadModel
              ? state.extra as ForumThreadModel
              : null;
          return ForumThreadScreen(threadId: threadId, seed: seed);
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
      GoRoute(
        path: AppRoutes.videoPlayerPath,
        name: AppRoutes.videoPlayer,
        builder: (context, state) {
          final args = state.extra;
          if (args is! VideoPlayerArgs) return const _RouteErrorScreen();
          return VideoPlayerScreen(url: args.url, title: args.title);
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

    // The in-app browser is reachable in every auth state — a signed-out user
    // opens it from Login ("Become an instructor"), a signed-in user from
    // Profile — so let it through before the auth branches below. Same for the
    // video player: free-preview lectures must play for guests too.
    if (location == AppRoutes.webViewPath ||
        location == AppRoutes.videoPlayerPath) {
      return null;
    }

    if (auth.isGuest) {
      return (onSplash || onOnboarding) ? AppRoutes.homePath : null;
    }

    // This is the only `await` on the path off the splash screen. If it ever
    // threw, the redirect future would complete with an error and the router
    // would sit on splash with nothing rendered to explain it — so treat any
    // failure as "no token" and let the user sign in again. (The storage layer
    // also caps this read with its own timeout.)
    String? token;
    try {
      token = await locator<AuthService>().readToken();
    } catch (e) {
      AppLogger.e('Redirect token read FAILED: $e', name: 'AUTH');
      token = null;
    }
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
      // (These used to build an unawaited `Future.delayed` and drop it on the
      // floor — a no-op that read like an intentional pause. Removed.)
      if (onOnboarding || onAuthFlow) return AppRoutes.loginPath;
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
