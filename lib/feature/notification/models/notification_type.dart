/// Every `type` the notifications API can put on a notification (mirrors the
/// server's `notification_type` enum).
///
/// Most values are instructor/admin-only and will never reach a student
/// account; they're listed anyway so a filter chip or a log line reads properly
/// if one ever does. See [studentFacing] for the set a student actually gets.
///
/// Parsed leniently: an unrecognised wire value maps to [NotificationType.unknown]
/// rather than throwing, so the app keeps rendering a notification the server
/// added after this build shipped — the message is still shown, it just gets a
/// generic icon. Routing is unaffected either way, because the destination
/// comes from the server's `target`/`deepLink`, never from the type.
enum NotificationType {
  // ── Reaches a student account ───────────────────────────────────────────
  welcome('welcome'),
  enrollment('enrollment'),
  transactionInitiated('transaction_initiated'),
  transactionCompleted('transaction_completed'),
  transactionRejected('transaction_rejected'),
  refundApproved('refund_approved'),
  refundRejected('refund_rejected'),
  coursePublished('course_published'),
  courseUnpublished('course_unpublished'),
  courseCompleted('course_completed'),
  certificateIssued('certificate_issued'),
  quizPassed('quiz_passed'),
  announcement('announcement'),
  qaAnswer('qa_answer'),
  moduleAssignment('module_assignment'),
  moduleNote('module_note'),
  moduleResource('module_resource'),
  moduleAnnouncement('module_announcement'),
  moduleQuery('module_query'),
  forumReply('forum_reply'),
  classReminder('class_reminder'),
  classCancelled('class_cancelled'),

  /// A class moved to a later slot (a "no class today" notice pushed the rest
  /// forward). Targets the notice's module; the class list must be refetched.
  classRescheduled('class_rescheduled'),

  /// A teacher graded a submitted assignment. Opens the class's Assignments
  /// tab on that assignment.
  assignmentGraded('assignment_graded'),

  /// Someone posted in a course chat the student belongs to. At most one
  /// unread per course; marking the chat read clears it server-side.
  chatMessage('chat_message'),

  /// Admin promotional/discount broadcast. Its target is a course when the
  /// admin scoped the promo to one, and null otherwise — never assume either
  /// from the type alone.
  promotion('promotion'),

  /// No automatic trigger — reaches a student only via the dashboard's manual
  /// "Send a notification" tool. Handled because nothing prevents it.
  review('review'),

  // ── Instructor / admin only ─────────────────────────────────────────────
  refundRequested('refund_requested'),
  courseRejected('course_rejected'),
  courseReviewReply('course_review_reply'),
  courseReviewSubmitted('course_review_submitted'),
  qaQuestion('qa_question'),
  forumThread('forum_thread'),
  forumReported('forum_reported'),
  forumModerated('forum_moderated'),
  modulePublished('module_published'),
  moduleAssignmentSubmitted('module_assignment_submitted'),
  offerResponded('offer_responded'),
  studentCheckedIn('student_checked_in'),
  instructorApplication('instructor_application'),
  instructorApproved('instructor_approved'),
  payoutReleased('payout_released'),

  /// A teacher pressed Start class — sent to admins and class managers only.
  /// The student app never shows it.
  classStarted('class_started'),

  unknown('unknown');

  const NotificationType(this.wire);

  /// The value the API sends and expects back in `?type=`.
  final String wire;

  static NotificationType fromWire(String? value) {
    if (value == null) return NotificationType.unknown;
    for (final type in NotificationType.values) {
      if (type.wire == value) return type;
    }
    return NotificationType.unknown;
  }

  /// The types a **student** account actually receives. Used to keep the filter
  /// sheet from offering chips that can only ever come back empty.
  static const Set<NotificationType> studentFacing = {
    NotificationType.welcome,
    NotificationType.enrollment,
    NotificationType.transactionInitiated,
    NotificationType.transactionCompleted,
    NotificationType.transactionRejected,
    NotificationType.refundApproved,
    NotificationType.refundRejected,
    NotificationType.coursePublished,
    NotificationType.courseUnpublished,
    NotificationType.courseCompleted,
    NotificationType.certificateIssued,
    NotificationType.quizPassed,
    NotificationType.announcement,
    NotificationType.qaAnswer,
    NotificationType.moduleAssignment,
    NotificationType.moduleNote,
    NotificationType.moduleResource,
    NotificationType.moduleAnnouncement,
    NotificationType.moduleQuery,
    NotificationType.forumReply,
    NotificationType.classReminder,
    NotificationType.classCancelled,
    NotificationType.classRescheduled,
    NotificationType.assignmentGraded,
    NotificationType.chatMessage,
    NotificationType.promotion,
    NotificationType.review,
  };

  /// Title-cased label built from the wire value ("certificate_issued" →
  /// "Certificate issued"). Only a fallback — prefer the label the server
  /// returns from `GET /notifications/filters`.
  String get label {
    final words = wire.split('_');
    if (words.isEmpty) return wire;
    final first = words.first;
    return [
      first.isEmpty ? first : first[0].toUpperCase() + first.substring(1),
      ...words.skip(1),
    ].join(' ');
  }
}

/// The named type bundles the API accepts in `?category=`. Sending a category
/// intersects with any `type` filters rather than replacing them.
enum NotificationCategory {
  commerce('commerce', 'Commerce'),
  content('content', 'Content'),
  account('account', 'Account'),
  review('review', 'Reviews');

  const NotificationCategory(this.wire, this.label);

  final String wire;
  final String label;

  static NotificationCategory? fromWire(String? value) {
    if (value == null) return null;
    for (final category in NotificationCategory.values) {
      if (category.wire == value) return category;
    }
    return null;
  }
}

/// The three push preference switches, and the types each one gates.
///
/// Push for a type covered by a switch is only sent when that switch is on.
/// Everything else a student receives — `welcome`, `enrollment`,
/// `course_completed`, `quiz_passed`, the `module_*` family, `class_reminder`
/// and `class_cancelled` — always pushes while `pushEnabled` is on: the server
/// treats those as one-off or account-critical rather than an opt-out content
/// stream. Mirroring the server's table here is what lets the settings screen
/// tell the user *which* notifications a switch actually silences.
///
/// These gate **push only**: a muted notification is still stored, still
/// arrives on the SSE stream and still shows in the in-app list.
enum NotificationPreferenceKey {
  courseUpdates(
    'courseUpdates',
    'Course updates',
    'Announcements, publishing changes and certificates',
    {
      NotificationType.announcement,
      NotificationType.coursePublished,
      NotificationType.courseUnpublished,
      NotificationType.certificateIssued,
    },
  ),
  transactionUpdates(
    'transactionUpdates',
    'Payments & refunds',
    'Checkout, payment confirmations and refund decisions',
    {
      NotificationType.transactionInitiated,
      NotificationType.transactionCompleted,
      NotificationType.transactionRejected,
      NotificationType.refundApproved,
      NotificationType.refundRejected,
    },
  ),
  qaUpdates(
    'qaUpdates',
    'Q&A and forum replies',
    'Answers to your questions and replies to your forum posts',
    {NotificationType.qaAnswer, NotificationType.forumReply},
  );

  const NotificationPreferenceKey(
    this.wire,
    this.label,
    this.description,
    this.types,
  );

  /// The JSON key in `GET`/`PATCH /notifications/preferences`.
  final String wire;
  final String label;
  final String description;

  /// The notification types this switch gates for push.
  final Set<NotificationType> types;
}
