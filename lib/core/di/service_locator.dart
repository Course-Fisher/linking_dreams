import 'dart:async';

import 'package:get_it/get_it.dart';

import '../../feature/advertisement/cubit/index.dart';
import '../../feature/advertisement/data/index.dart';
import '../../feature/advertisement/services/index.dart';
import '../../feature/auth/cubit/index.dart';
import '../../feature/auth/models/index.dart';
import '../../feature/auth/services/index.dart';
import '../../feature/chat/cubit/index.dart';
import '../../feature/chat/services/index.dart';
import '../../feature/course/cubit/index.dart';
import '../../feature/course/services/index.dart';
import '../../feature/forum/cubit/index.dart';
import '../../feature/forum/services/index.dart';
import '../../feature/home/cubit/index.dart';
import '../../feature/home/services/index.dart';
import '../../feature/learn/cubit/index.dart';
import '../../feature/learn/services/index.dart';
import '../../feature/learning/cubit/index.dart';
import '../../feature/learning/services/index.dart';
import '../../feature/notification/cubit/index.dart';
import '../../feature/notification/services/index.dart';
import '../../feature/onboarding/index.dart';
import '../../feature/profile/cubit/index.dart';
import '../../feature/profile/services/index.dart';
import '../../feature/support/cubit/index.dart';
import '../../feature/support/services/index.dart';
import '../../feature/wallet/cubit/index.dart';
import '../../feature/wallet/services/index.dart';
import '../../feature/wishlist/cubit/index.dart';
import '../../feature/wishlist/services/index.dart';
import '../../config/theme/theme_mode_controller.dart';
import '../error/index.dart';
import '../network/index.dart';
import '../utils/index.dart';

final GetIt locator = GetIt.instance;

Future<void> setupLocator({AppInfo? appInfo}) async {
  locator.registerSingleton<AppInfo>(appInfo ?? await AppInfo.load());

  // Read before the first frame so the app opens in the student's theme.
  final themeMode = ThemeModeController();
  await themeMode.load();
  locator.registerSingleton<ThemeModeController>(themeMode);

  locator.registerLazySingleton<ErrorReporter>(
    () => const CrashlyticsErrorReporter(),
  );

  locator.registerLazySingleton<ConnectivityService>(
    () => const ConnectivityServiceImpl(),
  );

  // Persistent, encrypted token store so sessions survive app restarts.
  locator.registerLazySingleton<TokenStorage>(() => SecureTokenStorage());

  locator.registerLazySingleton<ApiClient>(
    () => ApiClient(
      tokens: locator<TokenStorage>(),
      connectivity: locator<ConnectivityService>(),
      // Resolved lazily *inside* the callback, not captured here: ApiClient →
      // AuthCubit → AuthService → ApiClient is a cycle, and it only stays
      // acyclic because this runs long after registration, on a real 401.
      onUnauthorized: () => locator<AuthCubit>().onSessionExpired(),
    ),
  );

  // ── Auth ────────────────────────────────────────────────────────────────
  locator
    // Singleton: the Google SDK allows exactly one `initialize`, so the wrapper
    // that caches it must be shared rather than rebuilt per screen.
    ..registerLazySingleton<GoogleSignInService>(GoogleSignInServiceImpl.new)
    // Stateless (Apple's sheet keeps no session to reuse or clear), so this is
    // a singleton only to match its Google neighbour.
    ..registerLazySingleton<AppleSignInService>(AppleSignInServiceImpl.new)
    ..registerLazySingleton<AuthService>(
      () => AuthServiceImpl(
        locator<ApiClient>(),
        locator<TokenStorage>(),
        locator<GoogleSignInService>(),
        locator<AppleSignInService>(),
      ),
    )
    // Encrypted cache of the last resolved profile, so a launch without a
    // usable network still renders the signed-in UI with a real name.
    ..registerLazySingleton<AuthUserCache>(() => SecureAuthUserCache())
    // Singleton: the app-wide session source of truth (drives the router).
    ..registerLazySingleton<AuthCubit>(
      () => AuthCubit(locator<AuthService>(), locator<AuthUserCache>()),
    )
    // Factories: one short-lived form cubit per screen.
    ..registerFactory<LoginCubit>(
      () => LoginCubit(
        locator<AuthService>(),
        locator<AuthCubit>(),
        beforeEnter: (user) =>
            locator<PreferencesPromptGate>().checkFor(user.id),
      ),
    )
    ..registerFactory<SignupCubit>(() => SignupCubit(locator<AuthService>()))
    ..registerFactory<ForgotPasswordCubit>(
      () => ForgotPasswordCubit(locator<AuthService>()),
    )
    ..registerFactory<ChangePasswordCubit>(
      () => ChangePasswordCubit(locator<AuthService>()),
    )
    // One OTP cubit per screen, parameterised by the email + purpose the caller
    // (sign-up / forgot-password) hands over.
    ..registerFactoryParam<OtpVerificationCubit, OtpVerificationArgs, void>(
      (args, _) => OtpVerificationCubit(
        locator<AuthService>(),
        locator<AuthCubit>(),
        email: args.email,
        purpose: args.purpose,
      ),
    )
    // Reset-password cubit, parameterised by the verified email + OTP.
    ..registerFactoryParam<ResetPasswordCubit, ResetPasswordArgs, void>(
      (args, _) => ResetPasswordCubit(
        locator<AuthService>(),
        locator<AuthCubit>(),
        email: args.email,
        otp: args.otp,
      ),
    );
  unawaited(locator<AuthCubit>().bootstrap());

  // ── Onboarding ──────────────────────────────────────────────────────────
  // A one-time welcome tour gated by a persisted flag. The gate is a
  // Listenable folded into the router's refresh, and is loaded (like the auth
  // session) at startup so the router can decide before leaving the splash.
  locator
    ..registerLazySingleton<OnboardingStore>(() => SecureOnboardingStore())
    ..registerLazySingleton<OnboardingGate>(
      () => OnboardingGate(locator<OnboardingStore>()),
    );
  unawaited(locator<OnboardingGate>().load());

  // ── Advertisements ──────────────────────────────────────────────────────
  // The inventory cubit is a singleton on purpose: Home and every
  // course-detail page read the same ads, and the client has to do the
  // screen/course matching itself (the server's `courseId` filter is an exact
  // match, so it drops global ads). One fetch, shared by everyone.
  locator
    ..registerLazySingleton<AdvertisementService>(
      () => AdvertisementServiceImpl(locator<ApiClient>()),
    )
    ..registerLazySingleton<PopupFrequencyStore>(SecurePopupFrequencyStore.new)
    ..registerLazySingleton<AdvertisementCubit>(
      () => AdvertisementCubit(locator<AdvertisementService>()),
    )
    ..registerFactory<AdvertisementDetailCubit>(
      () => AdvertisementDetailCubit(locator<AdvertisementService>()),
    );

  // ── Home ────────────────────────────────────────────────────────────────
  locator
    ..registerLazySingleton<HomeService>(
      () => HomeServiceImpl(locator<ApiClient>()),
    )
    // Singleton, like the wishlist/profile cubits: the navigation shell resolves
    // it once and hands the same instance to the Home and Explore tabs, so
    // `ensureLoaded()` can actually be a no-op after the first fetch. As a
    // factory this handed out a fresh, `initial` cubit on every shell rebuild —
    // so every auth-state change (and every return from a non-shell route like
    // /login) re-ran the whole dashboard fetch and dropped Home back to
    // skeletons, while the previous instance leaked.
    ..registerLazySingleton<HomeCubit>(
      () => HomeCubit(locator<HomeService>(), locator<AuthCubit>()),
    )
    ..registerFactory<SearchCubit>(() => SearchCubit(locator<HomeService>()))
    ..registerFactory<InstructorCubit>(
      () => InstructorCubit(locator<HomeService>()),
    )
    ..registerFactory<CourseDetailCubit>(
      () => CourseDetailCubit(
        locator<HomeService>(),
        locator<AuthCubit>(),
        locator<LearningService>(),
      ),
    );

  locator
    ..registerLazySingleton<CourseService>(
      () => CourseServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<SectionsCubit>(
      () => SectionsCubit(locator<CourseService>()),
    )
    ..registerFactory<SectionDetailCubit>(
      () => SectionDetailCubit(locator<CourseService>()),
    )
    ..registerFactory<LessonDetailCubit>(
      () => LessonDetailCubit(locator<CourseService>()),
    )
    ..registerFactory<ReviewsCubit>(
      () => ReviewsCubit(locator<CourseService>()),
    )
    ..registerFactory<WriteReviewCubit>(
      () => WriteReviewCubit(locator<CourseService>(), locator<AuthCubit>()),
    )
    ..registerFactory<AnnouncementsCubit>(
      () => AnnouncementsCubit(locator<CourseService>()),
    )
    ..registerFactory<ResourcesCubit>(
      () => ResourcesCubit(locator<CourseService>()),
    );

  // My Learning
  locator
    ..registerLazySingleton<LearningService>(
      () => LearningServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<MyLearningCubit>(
      () => MyLearningCubit(locator<LearningService>()),
    );

  // Learn — the course player (modules + curriculum + per-module content).
  locator
    ..registerLazySingleton<LearnService>(
      () => LearnServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<LearnCubit>(() => LearnCubit(locator<LearnService>()))
    ..registerFactory<ModuleContentCubit>(
      () => ModuleContentCubit(locator<LearnService>()),
    );

  // Course chat — the per-course discussion room (one short-lived cubit per
  // chat screen; polls the message thread while open).
  locator
    ..registerLazySingleton<ChatService>(
      () => ChatServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<ChatCubit>(() => ChatCubit(locator<ChatService>()));

  // Course forums — Q&A / discussions (list + thread detail cubits).
  locator
    ..registerLazySingleton<ForumService>(
      () => ForumServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<ForumListCubit>(
      () => ForumListCubit(locator<ForumService>()),
    )
    ..registerFactory<ForumThreadCubit>(
      () => ForumThreadCubit(locator<ForumService>()),
    );

  // Payments / checkout — intent → native eSewa sheet → status verification
  // (docs/payment_api.md). One short-lived checkout cubit per course screen.
  // EsewaService (SDK wrapper) is stateless, so a singleton is fine.
  locator
    ..registerLazySingleton<EsewaService>(() => const EsewaService())
    ..registerLazySingleton<PaymentService>(
      () => PaymentServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<CheckoutCubit>(
      () => CheckoutCubit(locator<PaymentService>(), locator<EsewaService>()),
    )
    ..registerLazySingleton<ManualPaymentService>(
      () => ManualPaymentServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<ManualCheckoutCubit>(
      () => ManualCheckoutCubit(
        locator<PaymentService>(),
        locator<ManualPaymentService>(),
      ),
    )
    // Factory: one fetch per opened screen — the row's status is exactly what
    // the notification that opened it is about, so it must always be fresh.
    // Refunds are request-only for students: file one, then read where it
    // stands. The service is stateless, so a singleton is fine.
    ..registerLazySingleton<RefundService>(
      () => RefundServiceImpl(locator<ApiClient>()),
    )
    // Factory: one sheet, one request.
    ..registerFactory<RefundRequestCubit>(
      () => RefundRequestCubit(locator<RefundService>()),
    )
    ..registerFactory<TransactionDetailCubit>(
      () => TransactionDetailCubit(
        locator<PaymentService>(),
        locator<RefundService>(),
      ),
    )
    // Factory: one fresh `GET /transactions` fetch per opened screen.
    ..registerFactory<TransactionsListCubit>(
      () => TransactionsListCubit(locator<PaymentService>()),
    );

  // Wishlist — the cubit is a singleton so its state is shared app-wide
  // (Home course cards and the Wishlist tab toggle the same source of truth).
  locator
    ..registerLazySingleton<WishlistService>(
      () => WishlistServiceImpl(locator<ApiClient>()),
    )
    ..registerLazySingleton<WishlistCubit>(
      () => WishlistCubit(locator<WishlistService>(), locator<AuthCubit>()),
    );

  // Notifications — the cubit is a singleton because the bell badge (Home
  // header) and the notifications list must never disagree: marking something
  // read in the list has to drop the badge, and an SSE arrival has to bump it.
  // It owns both live channels (SSE stream + FCM registration) for the same
  // reason — one session, one stream, one device token.
  locator
    ..registerLazySingleton<NotificationService>(
      () => NotificationServiceImpl(locator<ApiClient>()),
    )
    ..registerLazySingleton<NotificationStreamService>(
      () => NotificationStreamServiceImpl(locator<ApiClient>()),
    )
    ..registerLazySingleton<PushService>(FirebasePushService.new)
    ..registerLazySingleton<NotificationCubit>(
      () => NotificationCubit(
        locator<NotificationService>(),
        locator<NotificationStreamService>(),
        locator<PushService>(),
        locator<AuthCubit>(),
      ),
    )
    // Factory: one short-lived cubit per settings screen.
    ..registerFactory<NotificationPreferencesCubit>(
      () => NotificationPreferencesCubit(locator<NotificationService>()),
    );

  // Help & support — public FAQs + contact channels, fetched per visit.
  locator
    ..registerLazySingleton<SupportService>(
      () => SupportServiceImpl(locator<ApiClient>()),
    )
    ..registerFactory<SupportCubit>(
      () => SupportCubit(locator<SupportService>()),
    )
    // App-wide: the customer-care button sits on every screen, so its
    // contacts are fetched once and shared rather than per screen.
    ..registerLazySingleton<CustomerCareCubit>(
      () => CustomerCareCubit(locator<SupportService>()),
    )
    ..registerFactory<CertificatesCubit>(
      () => CertificatesCubit(locator<LearningService>()),
    );

  // Profile — the cubit is a singleton so the Profile tab, Edit Profile and
  // Preferences screens share and mutate one profile state.
  locator
    ..registerLazySingleton<ProfileService>(
      () => ProfileServiceImpl(locator<ApiClient>()),
    )
    // Takes AuthCubit so the header can paint from the cached session user
    // while `GET /students/me` refreshes behind it.
    ..registerLazySingleton<ProfileCubit>(
      () => ProfileCubit(locator<ProfileService>(), locator<AuthCubit>()),
    )
    ..registerFactory<PreferencesCubit>(
      () => PreferencesCubit(locator<HomeService>()),
    )
    // Mirrors the server's `needsInterests`: the router shows the interests
    // screen before Home while it's pending; the screen clears it on save/skip.
    ..registerLazySingleton<PreferencesPromptGate>(
      () => PreferencesPromptGate(
        fetchNeedsInterests: () async => (await locator<ProfileService>()
                .fetchProfile())
            .dataOrNull
            ?.needsInterests,
      ),
    );
  // A restored session (app launch) is checked here; sign-in checks before it
  // hands over the session (see LoginCubit).
  locator<PreferencesPromptGate>().attach(locator<AuthCubit>());
}
