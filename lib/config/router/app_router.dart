import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/index.dart';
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
          // The email + purpose ride in via `extra` (never in the URL). Without
          // them there's nothing to verify, so fall back to the error screen.
          final args = state.extra;
          if (args is! OtpVerificationArgs) return const _RouteErrorScreen();
          return OtpVerificationScreen(args: args);
        },
      ),
      GoRoute(
        path: AppRoutes.resetPasswordPath,
        name: AppRoutes.resetPassword,
        builder: (context, state) {
          // Carries the verified email + entered OTP via `extra`.
          final args = state.extra;
          if (args is! ResetPasswordArgs) return const _RouteErrorScreen();
          return ResetPasswordScreen(args: args);
        },
      ),
      GoRoute(
        path: AppRoutes.searchPath,
        name: AppRoutes.search,
        builder: (context, state) {
          // Optional pre-seed (keyword / category) when arriving from Explore.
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
          // A partial instructor may ride in via `extra` to render instantly
          // while `GET /instructors/:id` loads the full profile.
          final seed = state.extra is InstructorModel
              ? state.extra as InstructorModel
              : null;
          return InstructorProfileScreen(instructorId: id, seed: seed);
        },
      ),
      // Profile sub-routes are pushed on top of the shell, so they carry the
      // shared ProfileCubit themselves to stay in sync with the Profile tab.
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
            // Post-signup one-time flow ("Save & exit" / "Start learning")
            // vs. the regular editable screen from Home/Profile.
            onboarding: state.uri.queryParameters['onboarding'] == 'true',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.webViewPath,
        name: AppRoutes.webView,
        builder: (context, state) {
          // URL + title ride in via `extra`; without them there's nothing to
          // show, so fall back to the error screen.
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

  /// Central auth guard:
  /// - while the session (or onboarding flag) is still resolving → hold on the
  ///   splash screen;
  /// - first launch, signed out → show the onboarding tour first;
  /// - signed out (post-onboarding) → only the auth-flow screens are reachable;
  /// - signed in → the auth/splash/onboarding screens bounce to home.
  static String? _redirect(BuildContext context, GoRouterState state) {
    final auth = locator<AuthCubit>().state;
    final onboarding = locator<OnboardingGate>();
    final location = state.matchedLocation;
    final onSplash = location == AppRoutes.splashPath;
    final onOnboarding = location == AppRoutes.onboardingPath;
    final onAuthFlow = AppRoutes.authFlowPaths.contains(location);

    // Hold on the splash until both the session and the onboarding flag are
    // known, so returning users never flash the tour before it's known they've
    // already seen it.
    if (!auth.isResolved || !onboarding.loaded) {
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

    if (auth.isAuthenticated) {
      // Fresh sign-up: route to the one-time category-preferences onboarding
      // before anything else. Cleared by the screen on save / "Save & exit".
      if (locator<PreferencesPromptGate>().pending &&
          location != AppRoutes.preferencesPath) {
        return '${AppRoutes.preferencesPath}?onboarding=true';
      }
      return (onSplash || onOnboarding || onAuthFlow)
          ? AppRoutes.homePath
          : null;
    }

    // Guest ("skipped" login): free to browse the app and to revisit the auth
    // screens to sign in later; only the splash/onboarding bounce them in.
    if (auth.isGuest) {
      return (onSplash || onOnboarding) ? AppRoutes.homePath : null;
    }

    // Unauthenticated + first launch: the tour comes before anything else.
    if (!onboarding.completed) {
      return onOnboarding ? null : AppRoutes.onboardingPath;
    }

    // Onboarded but signed out: the tour is done, so bounce it to login;
    // otherwise allow the auth-flow screens and send everything else to login.
    if (onOnboarding) return AppRoutes.loginPath;
    return onAuthFlow ? null : AppRoutes.loginPath;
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
