/// Relative API paths for the Course Fisher **student** API.
///
/// The host comes from `AppConfig.baseUrl`; these are path segments only.
/// Constants are for fixed paths; methods build parameterised (`:id`) paths.
/// Auth is mounted under `/api/auth/*`; everything else is rooted at the host.
/// See `docs/student_api.md` for the full student-facing API reference.
abstract final class ApiEndpoints {
  const ApiEndpoints._();

  // ── Auth — Better Auth (public) ────────────────────────────────────────────
  static const String signUpEmail = '/api/auth/sign-up/email';
  static const String signInEmail = '/api/auth/sign-in/email';
  static const String signInSocial = '/api/auth/sign-in/social';
  static const String signOut = '/api/auth/sign-out';
  static const String getSession = '/api/auth/get-session';
  // Link-based reset (web dashboard only — the mobile app uses the OTP flow).
  static const String forgetPassword = '/api/auth/forget-password';
  static const String resetPassword = '/api/auth/reset-password';
  static const String sendVerificationEmail =
      '/api/auth/send-verification-email';

  /// Session-protected: change the signed-in user's password. Takes the current
  /// password (re-authentication) and, with `revokeOtherSessions`, rotates the
  /// caller's own session — the response carries the replacement token.
  static const String changePassword = '/api/auth/change-password';

  // ── Password reset via email OTP (mobile) ───────────────────────────────────
  // Step 1: email a 6-digit code. Step 2: verify the code + set a new password.
  static const String emailOtpRequestPasswordReset =
      '/api/auth/email-otp/request-password-reset';
  static const String emailOtpResetPassword =
      '/api/auth/email-otp/reset-password';

  // ── Sign-up email verification via OTP ──────────────────────────────────────
  // Sign-up emails a 6-digit OTP (mandatory). verify-email verifies it and
  // returns a session; send-verification-otp resends (rate-limited 3/60s).
  static const String emailOtpSendVerification =
      '/api/auth/email-otp/send-verification-otp';
  static const String emailOtpVerifyEmail = '/api/auth/email-otp/verify-email';

  // ── Profile & preferences ──────────────────────────────────────────────────
  static const String studentsMe = '/students/me';
  static const String studentsMePreferences = '/students/me/preferences';
  static const String studentsMeAvatar = '/students/me/avatar';

  /// Dropdown lists for the profile form (academic backgrounds, occupations).
  static const String studentsMeOptions = '/students/me/options';

  /// `POST` — skip choosing interests; clears `needsInterests`.
  static const String studentsMePreferencesSkip =
      '/students/me/preferences/skip';
  static const String me = '/students/me';
  static const String preferences = '/students/me/preferences';

  // ── Help & support ──────────────────────────────────────────────────────────
  static const String faqs = '/faqs';
  static const String settingsContact = '/settings/contact';
  static const String customerCare = '/customer-care';

  // ── Advertisements ──────────────────────────────────────────────────────────
  // Distinct from `/banners` above: a separate, actually-populated promo
  // inventory that carries its own placement/screen targeting and a detail
  // page. Public — no auth required on either endpoint.
  static const String advertisements = '/advertisements';
  static String advertisement(Object id) => '/advertisements/$id';

  // ── Home ────────────────────────────────────────────────────────────────────
  static const String banners = '/banners';
  static String banner(Object id) => '/banners/$id';
  static const String categories = '/categories';
  static String category(Object id) => '/categories/$id';

  // ── Courses ──────────────────────────────────────────────────────────────────
  static const String courses = '/courses';
  static const String coursesRecommended = '/courses/recommended';
  static const String coursesShowcase = '/courses/showcase';
  static const String recommendedCourses = '/courses/recommended';
  static String courseDetail(int id) => '/courses/$id/preview';
  static String coursePreview(Object id) => '/courses/$id/preview';
  static String courseRelated(Object id) => '/courses/$id/related';
  static String courseModules(Object id) => '/courses/$id/modules';

  /// Installment bundles for a course — the purchasable groups of modules,
  /// each carrying the caller's own ownership (`isUnlocked`, `ownedModuleIds`,
  /// `pricePaid`, `purchasedAt`).
  static String courseBundles(Object id) => '/courses/$id/modules/bundles';

  /// GET /courses/:courseId/modules/:moduleId — details of a single module
  /// (including joinClassUrl and recordedClassUrl).
  static String courseModuleDetail(Object courseId, Object moduleId) =>
      '/courses/$courseId/modules/$moduleId';

  /// Records the student's response to a promo `offer` module (the banner's
  /// call-to-action). Returns the created response row.
  static String moduleRespond(Object courseId, Object moduleId) =>
      '/courses/$courseId/modules/$moduleId/respond';

  // ── Learn (course player) ────────────────────────────────────────────────
  /// Sections → lessons (videos) for the "Course Content" tab.
  static String courseCurriculum(Object id) => '/courses/$id/curriculum';

  // Course-wide completion header (totalModules / completedModules / percent)
  // reuses the existing `courseProgress(courseId)` path below.

  /// Per-module content (all lesson-scoped to a live-class module).
  static String moduleNotes(Object moduleId) => '/modules/$moduleId/notes';
  static String moduleResources(Object moduleId) =>
      '/modules/$moduleId/resources';
  static String moduleAssignments(Object moduleId) =>
      '/modules/$moduleId/assignments';
  static String moduleAnnouncements(Object moduleId) =>
      '/modules/$moduleId/announcements';
  static String moduleProgressMe(Object moduleId) =>
      '/modules/$moduleId/progress/me';

  /// Assignment submissions: the student's own (per course), and the POST to
  /// create/overwrite one for a given assignment.
  static String courseModuleAssignmentSubmissionsMine(Object courseId) =>
      '/courses/$courseId/module-assignments/submissions/mine';
  static String moduleAssignmentSubmissions(Object assignmentId) =>
      '/module-assignments/$assignmentId/submissions';

  // ── Course chat (per-course discussion room) ─────────────────────────────
  /// `GET` paginated messages / `POST` a new message.
  static String courseChatMessages(Object courseId) =>
      '/courses/$courseId/chat/messages';

  /// `PATCH` (edit) / `DELETE` a single message.
  static String courseChatMessage(Object courseId, Object messageId) =>
      '/courses/$courseId/chat/messages/$messageId';

  /// `POST` — advance this course's read marker (`lastReadMessageId`).
  static String courseChatRead(Object courseId) =>
      '/courses/$courseId/chat/read';

  /// `GET` — unread count for this course's room.
  static String courseChatUnread(Object courseId) =>
      '/courses/$courseId/chat/unread';

  /// `GET` paginated members of this course's room.
  static String courseChatMembers(Object courseId) =>
      '/courses/$courseId/chat/members';

  /// `GET` — unread counts across every room the caller belongs to.
  static const String chatUnread = '/chat/unread';

  // ── Course forums (Q&A / discussions) ────────────────────────────────────
  /// `GET` paginated threads (filter: type/sort/search/section/lesson) /
  /// `POST` a new thread.
  static String courseForumThreads(Object courseId) =>
      '/courses/$courseId/forum/threads';

  /// `GET` a thread (with its posts) / `PATCH` / `DELETE`.
  static String forumThread(Object threadId) => '/forum/threads/$threadId';

  /// `POST` / `DELETE` — toggle the caller's upvote on a thread.
  static String forumThreadVote(Object threadId) =>
      '/forum/threads/$threadId/vote';

  /// `POST` — report a thread `{ reason, details? }`.
  static String forumThreadReport(Object threadId) =>
      '/forum/threads/$threadId/report';

  /// `GET`? / `POST` — a thread's replies. `POST` creates one `{ body, parentId? }`.
  static String forumThreadPosts(Object threadId) =>
      '/forum/threads/$threadId/posts';

  /// `PATCH` (edit / mark answer) / `DELETE` a post.
  static String forumPost(Object postId) => '/forum/posts/$postId';

  /// `POST` / `DELETE` — toggle the caller's upvote on a post.
  static String forumPostVote(Object postId) => '/forum/posts/$postId/vote';

  /// `POST` — report a post `{ reason, details? }`.
  static String forumPostReport(Object postId) => '/forum/posts/$postId/report';

  static String course(Object id) => '/courses/$id';

  static String instructor(Object id) => '/instructors/$id';

  static String courseSections(Object courseId) =>
      '/courses/$courseId/sections';

  static String courseSectionDetail(int courseId, int sectionId) =>
      '/courses/$courseId/sections/$sectionId';
  static String courseSection(Object courseId, Object id) =>
      '/courses/$courseId/sections/$id';

  static String courseReviews(Object courseId) => '/courses/$courseId/reviews';
  static String courseReview(Object courseId, Object id) =>
      '/courses/$courseId/reviews/$id';

  static String courseAnnouncements(Object courseId) =>
      '/courses/$courseId/announcements';

  static String courseResources(Object courseId) =>
      '/courses/$courseId/resources';

  static String sectionLessons(Object sectionId) =>
      '/sections/$sectionId/lessons';

  static String lessonDetail(int sectionId, int lessonId) =>
      '/sections/$sectionId/lessons/$lessonId';
  static String sectionLesson(Object sectionId, Object id) =>
      '/sections/$sectionId/lessons/$id';

  static String resource(Object id) => '/resources/$id';

  // ── Enrollments & payments ──────────────────────────────────────────────────
  static const String enrollmentIntent = '/enrollments/intent';
  static const String enrollmentsHistory = '/enrollments/history';
  static const String enrollmentHistory = '/enrollments/history';

  static String enrollmentDetail(int id) => '/enrollments/$id';
  static String enrollment(Object id) => '/enrollments/$id';

  /// The caller's enrollment for one course, or `404` when there isn't one.
  ///
  /// A second opinion on `myEnrollmentStatus`, not a duplicate of it: the
  /// preview's field is one word the backend's vocabulary can outgrow, and
  /// when it does the course page silently reads "not enrolled" while
  /// `POST /enrollments/intent` answers `409`. `docs/payment_api.md` names
  /// this endpoint as the thing to re-check in exactly that case.
  static String enrollmentByCourse(int courseId) =>
      '/enrollments/course/$courseId';

  // Payment legs of checkout (docs/payment_mobile.md). On mobile `provider` is
  // always `esewa_sdk`. `intent` starts checkout; `initiate` opens a NEW
  // attempt on an existing order (retries only); the status poll is the
  // authoritative post-payment check.
  static String paymentStatus(String provider, String providerRef) =>
      '/payments/$provider/status/$providerRef';

  static String paymentInitiate(String provider) =>
      '/payments/$provider/initiate';

  /// The caller's orders. Takes `status` and `courseId` as query parameters —
  /// one course's order comes from `?courseId=`, not a path of its own.
  static const String transactions = '/transactions';
  static String transaction(Object id) => '/transactions/$id';
  static String transactionInvoice(Object id) => '/transactions/$id/invoice';
  static String transactionReceipt(Object id) => '/transactions/$id/receipt';
  static String transactionPaymentProof(Object id) =>
      '/transactions/$id/payment-proof';

  /// Refund requests. `POST` files one against a completed transaction;
  /// `GET` lists the caller's (query: `status`, `page`, `limit`).
  static const String refunds = '/refunds';
  static String refund(Object id) => '/refunds/$id';

  // Manual (QR) checkout — one platform-wide QR image (docs/enrollment.md).
  static const String paymentQr = '/settings/payment-qr';

  // ── Learning ─────────────────────────────────────────────────────────────────
  static String lessonProgress(Object lessonId) =>
      '/lessons/$lessonId/progress';
  static String courseProgress(Object courseId) =>
      '/courses/$courseId/progress';
  static String courseQuizzes(Object courseId) => '/courses/$courseId/quizzes';
  static String quiz(Object id) => '/quizzes/$id';
  static String quizAttempts(Object id) => '/quizzes/$id/attempts';
  static String courseQuestions(Object courseId) =>
      '/courses/$courseId/questions';
  static String question(Object id) => '/questions/$id';
  static String questionAnswers(Object id) => '/questions/$id/answers';
  static String answer(Object id) => '/answers/$id';
  static String courseSessions(Object courseId) =>
      '/courses/$courseId/sessions';
  static String classSession(Object id) => '/sessions/$id';
  static String courseAttendanceMe(Object courseId) =>
      '/courses/$courseId/attendance/me';
  static const String certificates = '/certificates';
  static String verifyCertificate(Object uid) => '/certificates/verify/$uid';

  // ── Wishlists ────────────────────────────────────────────────────────────────
  static const String wishlists = '/wishlists';
  static String wishlistItem(int id) => '/wishlists/$id';
  static String wishlist(Object id) => '/wishlists/$id';

  // ── Notifications ────────────────────────────────────────────────────────────
  // Two delivery channels (FCM push + the SSE stream) on top of a list that is
  // always the source of truth — see docs/notifications_mobile.md.
  static const String notifications = '/notifications';
  static const String unreadNotifications = '/notifications/unread';
  static String notification(Object id) => '/notifications/$id';
  static String readNotification(Object id) => '/notifications/$id/read';
  static const String readAllNotifications = '/notifications/read-all';

  /// Advisory chip set for the filter UI — categories + types worth offering.
  static const String notificationFilters = '/notifications/filters';
  static const String notificationStream = '/notifications/stream';
  static const String notificationPreferences = '/notifications/preferences';
  static const String deviceTokens = '/notifications/device-tokens';
  static String deviceToken(String token) =>
      '/notifications/device-tokens/$token';

  // ── Sample (temporary) ───────────────────────────────────────────────────────
  // The Home theme-showcase still calls this JSONPlaceholder URL until the real
  // banners/categories home is built. Absolute, so it ignores the base URL.
  static const String dashboard =
      'https://jsonplaceholder.typicode.com/users/1';
}
