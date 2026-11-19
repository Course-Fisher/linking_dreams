/// Type-safe route names and paths used across the app.
///
/// Prefer navigating with `context.goNamed(AppRoutes.home)` /
/// `context.pushNamed(...)` using these constants so paths live in one place.
abstract final class AppRoutes {
  const AppRoutes._();

  static const String splash = 'splash';
  static const String splashPath = '/';

  static const String onboarding = 'onboarding';
  static const String onboardingPath = '/onboarding';

  static const String login = 'login';
  static const String loginPath = '/login';

  static const String signup = 'signup';
  static const String signupPath = '/signup';

  static const String forgotPassword = 'forgot-password';
  static const String forgotPasswordPath = '/forgot-password';

  static const String otpVerification = 'otp-verification';
  static const String otpVerificationPath = '/verify-otp';

  static const String resetPassword = 'reset-password';
  static const String resetPasswordPath = '/reset-password';

  static const String home = 'home';
  static const String homePath = '/home';

  static const String explore = 'explore';
  static const String explorePath = '/explore';

  /// The unauthenticated entry points — the redirect guard lets these through
  /// when there's no session. The OTP + reset screens are reachable while signed
  /// out (they're the steps before the session exists).
  static const Set<String> authFlowPaths = {
    loginPath,
    signupPath,
    forgotPasswordPath,
    otpVerificationPath,
    resetPasswordPath,
  };

  static const String search = 'search';
  static const String searchPath = '/search';

  /// An advertisement's own page. Public — reachable by guests, like the ads
  /// themselves.
  static const String advertisementDetail = 'advertisement-detail';
  static const String advertisementDetailPath = '/advertisements/:id';

  static const String courseDetail = 'course-detail';
  static const String courseDetailPath = '/courses/:id';

  static const String learn = 'learn';
  static const String learnPath = '/courses/:courseId/learn';

  static const String courseChat = 'course-chat';
  static const String courseChatPath = '/courses/:courseId/chat';

  static const String courseForum = 'course-forum';
  static const String courseForumPath = '/courses/:courseId/forum';

  static const String forumThread = 'forum-thread';
  static const String forumThreadPath = '/forum/threads/:id';

  static const String courseSections = 'course-sections';
  static const String courseSectionsPath = '/courses/:courseId/sections';

  static const String sectionDetail = 'section-detail';
  static const String sectionDetailPath =
      '/courses/:courseId/sections/:sectionId';

  static const String lessonDetail = 'lesson-detail';
  static const String lessonDetailPath =
      '/sections/:sectionId/lessons/:lessonId';

  static const String courseReviews = 'course-reviews';
  static const String courseReviewsPath = '/courses/:courseId/reviews';

  static const String courseAnnouncements = 'course-announcements';
  static const String courseAnnouncementsPath =
      '/courses/:courseId/announcements';

  static const String courseResources = 'course-resources';
  static const String courseResourcesPath = '/courses/:courseId/resources';

  static const String instructor = 'instructor';
  static const String instructorPath = '/instructors/:id';

  static const String myLearning = 'my-learning';
  static const String myLearningPath = '/my-learning';

  static const String wishlist = 'wishlist';
  static const String wishlistPath = '/wishlist';

  static const String profile = 'profile';
  static const String profilePath = '/profile';

  static const String editProfile = 'edit-profile';
  static const String editProfilePath = '/profile/edit';

  static const String preferences = 'preferences';
  static const String preferencesPath = '/profile/preferences';

  /// Signed-in password change (Profile → Account). Deliberately *not* one of
  /// [authFlowPaths]: it needs a live session, and the guard sends a signed-out
  /// user to login the moment the change ends this device's session.
  static const String changePassword = 'change-password';
  static const String changePasswordPath = '/profile/change-password';

  /// The notifications list (bell → here, and where a push tap lands).
  static const String notifications = 'notifications';
  static const String notificationsPath = '/notifications';

  /// "My Transactions" — every order the student has placed (`GET
  /// /transactions`), newest first. Zero extra segments, so it can never
  /// collide with [transactionDetailPath] or [transactionForCoursePath].
  static const String transactionsList = 'transactions-list';
  static const String transactionsListPath = '/transactions';

  /// Read-only order/payment view — where `transaction`-targeted notifications
  /// land (`transaction_initiated`, `refund_approved`, `refund_rejected`).
  ///
  /// Accepts an optional `?courseId=` hint: when the order id is only a
  /// *candidate* (see `NotificationDeepLink`), the screen verifies the fetched
  /// order belongs to that course and recovers the right one if it doesn't.
  static const String transactionDetail = 'transaction-detail';
  static const String transactionDetailPath = '/transactions/:id';

  /// The same screen, addressed by course instead of by order id — "the payment
  /// for this course". Used by `transaction_completed` taps, whose payload
  /// names the course and not the order. Two segments, so it can never collide
  /// with [transactionDetailPath].
  static const String transactionForCourse = 'transaction-for-course';
  static const String transactionForCoursePath =
      '/transactions/course/:courseId';

  /// Push preference switches, reachable from Profile → Notifications and from
  /// the tune action on the notifications list.
  static const String notificationSettings = 'notification-settings';
  static const String notificationSettingsPath = '/profile/notifications';

  /// In-app browser (e.g. the "Become an instructor" dashboard sign-up). URL +
  /// title ride in via `extra`. Reachable in any auth state.
  static const String webView = 'web-view';
  static const String webViewPath = '/webview';

  static const String videoPlayer = 'video-player';
  static const String videoPlayerPath = '/video';

  /// Help & support — FAQs and contact channels. Public endpoints, so
  /// reachable by guests too.
  static const String helpSupport = 'help-support';
  static const String helpSupportPath = '/help';

  /// The student's certificates (`GET /certificates`), and where a
  /// `certificate`-targeted notification lands. `?courseId=` opens that
  /// course's certificate on arrival.
  static const String certificates = 'certificates';
  static const String certificatesPath = '/certificates';
}
