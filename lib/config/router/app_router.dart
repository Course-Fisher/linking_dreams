import 'package:debug_deck/debug_deck.dart';
import 'package:flutter/foundation.dart';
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
    // go_router's own logging, independent of [AppLogger] — left on, it prints
    // every redirect and route change (ids and query strings included) to the
    // device console in a shipped build.
    debugLogDiagnostics: kDebugMode,
    observers: [
      routeObserver,
      if (kDebugMode && DebugTools.enabled) DebugTools.routeObserver,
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
        path: AppRoutes.advertisementDetailPath,
        name: AppRoutes.advertisementDetail,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) {
            return const _RouteErrorScreen();
          }
          // The tapped list item rides along as a seed so the page paints
          // immediately — the detail endpoint returns the identical object,
          // so there is nothing to wait for before drawing.
          final seed = state.extra;
          return AdvertisementDetailScreen(
            id: id,
            seed: seed is AdvertisementModel ? seed : null,
          );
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
          // `?moduleId=` comes from a notification deep link
          // (`linkingdreams://module/88?courseId=12`) and opens that live class
          // instead of the first playable one.
          // `?tab=` / `?itemId=` open a class tab on one item (an
          // assignment, a note …) — set by notification deep links.
          final query = state.uri.queryParameters;
          return LearnScreen(
            courseId: courseId,
            courseTitle: title,
            initialModuleId: int.tryParse(query['moduleId'] ?? ''),
            initialTab: query['tab'],
            initialItemId: int.tryParse(query['itemId'] ?? ''),
          );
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
          // `?rating=4` opens on that star's reviews — the course-detail
          // histogram links straight into a filtered list. Junk is ignored
          // rather than erroring: the filter is a convenience, not the route.
          final rating = int.tryParse(
            state.uri.queryParameters['rating'] ?? '',
          );
          return ReviewsScreen(
            courseId: courseId,
            initialRating: rating != null && rating >= 1 && rating <= 5
                ? rating
                : null,
          );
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
      GoRoute(
        path: AppRoutes.changePasswordPath,
        name: AppRoutes.changePassword,
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.helpSupportPath,
        name: AppRoutes.helpSupport,
        builder: (context, state) => const HelpSupportScreen(),
      ),
      GoRoute(
        path: AppRoutes.certificatesPath,
        name: AppRoutes.certificates,
        builder: (context, state) => CertificatesScreen(
          highlightCourseId: int.tryParse(
            state.uri.queryParameters['courseId'] ?? '',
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
        path: AppRoutes.transactionsListPath,
        name: AppRoutes.transactionsList,
        builder: (context, state) => const TransactionsListScreen(),
      ),
      // Order id in the path; `?courseId=` is the optional cross-check for a
      // candidate id (a `transaction_completed` tap).
      GoRoute(
        path: AppRoutes.transactionDetailPath,
        name: AppRoutes.transactionDetail,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const _RouteErrorScreen();
          return TransactionDetailScreen(
            transactionId: id,
            courseId: int.tryParse(state.uri.queryParameters['courseId'] ?? ''),
          );
        },
      ),
      // No order id known — the screen finds the course's own payment.
      GoRoute(
        path: AppRoutes.transactionForCoursePath,
        name: AppRoutes.transactionForCourse,
        builder: (context, state) {
          final courseId = int.tryParse(state.pathParameters['courseId'] ?? '');
          if (courseId == null) return const _RouteErrorScreen();
          return TransactionDetailScreen(courseId: courseId);
        },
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
    final onboarding = locator<OnboardingGate>();

    // Everything the decision needs, gathered here so the decision itself can
    // stay a pure function (and be unit-tested without a router or a locator).
    //
    // The token read is the only `await` on the path off the splash screen. If
    // it ever threw, the redirect future would complete with an error and the
    // router would sit on splash with nothing rendered to explain it — so treat
    // any failure as "no token" and let the user sign in again. (The storage
    // layer also caps this read with its own timeout.)
    String? token;
    try {
      token = await locator<AuthService>().readToken();
    } catch (e) {
      AppLogger.e('Redirect token read FAILED: $e', name: 'AUTH');
      token = null;
    }

    final auth = locator<AuthCubit>().state;

    return resolveRedirect(
      location: state.matchedLocation,
      onboardingLoaded: onboarding.loaded,
      onboardingCompleted: onboarding.completed,
      isGuest: auth.isGuest,
      isAuthenticated: auth.isAuthenticated,
      sessionResolved: auth.isResolved,
      hasToken: token != null && token.isNotEmpty,
      preferencesPending: locator<PreferencesPromptGate>().pending,
    );
  }

  /// The routing decision behind [_redirect], as a pure function of the session
  /// and gate state. Returns the path to redirect to, or `null` to stay put.
  ///
  /// Extracted so the launch matrix (splash / onboarding / auth flow × guest /
  /// signed-in / signed-out) is testable directly — two regressions hid in here
  /// precisely because it could only be exercised by running the whole app.
  @visibleForTesting
  static String? resolveRedirect({
    required String location,
    required bool onboardingLoaded,
    required bool onboardingCompleted,
    required bool isGuest,
    required bool isAuthenticated,
    required bool sessionResolved,
    required bool hasToken,
    required bool preferencesPending,
  }) {
    final onSplash = location == AppRoutes.splashPath;
    final onOnboarding = location == AppRoutes.onboardingPath;
    final onAuthFlow = AppRoutes.authFlowPaths.contains(location);

    // Hold on splash until the persisted onboarding flag is known, so a
    // returning user never sees a flash of the tour they already finished.
    if (!onboardingLoaded) {
      return onSplash ? null : AppRoutes.splashPath;
    }

    // The in-app browser is reachable in every auth state — a signed-out user
    // opens it from Login ("Become an instructor"), a signed-in user from
    // Profile — so let it through before the auth branches below. Same for the
    // video player: free-preview lectures must play for guests too.
    if (location == AppRoutes.webViewPath ||
        location == AppRoutes.videoPlayerPath ||
        location == AppRoutes.helpSupportPath) {
      return null;
    }

    if (isGuest) {
      return (onSplash || onOnboarding) ? AppRoutes.homePath : null;
    }

    // Which session does the router trust — the cubit, or the token on disk?
    //
    // Only until the cubit has answered. While it's still resolving (status
    // `unknown`, i.e. the launch path) the stored token is the only signal
    // available, and using it is what keeps a returning user off a flash of the
    // login screen. The moment the cubit HAS resolved, it becomes the only
    // signal that counts.
    //
    // Reading `hasToken` unconditionally is what caused the reported bug. Every
    // screen gates its content on the *cubit* (`AuthState.isAuthenticated`),
    // while this gated app access on the *token*, so any drift between the two
    // — a token still on disk after a sign-out whose delete failed, or a session
    // the cubit rejected without the storage wipe landing — put the app in a
    // state where the tabs all showed the "Log in" gate but `/login` itself was
    // an auth-flow path with `hasToken` true, and so bounced straight back to
    // `/home`. Tapping Log in could never reach the login screen.
    final signedIn = sessionResolved ? isAuthenticated : hasToken;

    if (signedIn) {
      if (preferencesPending && location != AppRoutes.preferencesPath) {
        return '${AppRoutes.preferencesPath}?onboarding=true';
      }
      return (onSplash || onOnboarding || onAuthFlow)
          ? AppRoutes.homePath
          : null;
    }

    // ── Signed out, and not browsing as a guest ──────────────────────────
    if (!onboardingCompleted) {
      return onOnboarding ? null : AppRoutes.onboardingPath;
    }

    // Onboarding is done and there's no session. The auth flow is the only
    // place a signed-out non-guest belongs, so let them move freely inside it
    // (Sign up, Forgot password, OTP and Reset password all live there) and
    // send them to Login from anywhere else.
    //
    // "Anywhere else" is not just splash/onboarding: it's also every in-app
    // screen they can be sitting on when the session ends — the Profile tab
    // they just logged out from, or whatever screen a 401 expired the session
    // under. Those used to return null, which left the user parked inside the
    // tab shell in a signed-out state, staring at a login gate that the guard
    // was supposed to have moved them past.
    //
    // Guests never reach here (they return above), so this can't strand
    // someone who deliberately chose to browse without an account.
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
