/// Every `type` the notifications API can put on a student notification
/// (mirrors the server's `notificationTypeEnum`).
///
/// Parsed leniently: an unrecognised wire value maps to [NotificationType.unknown]
/// rather than throwing, so the app keeps rendering a notification the server
/// added after this build shipped — the message is still shown, it just gets a
/// generic icon and no deep link.
enum NotificationType {
  welcome('welcome'),
  enrollment('enrollment'),
  transactionInitiated('transaction_initiated'),
  transactionCompleted('transaction_completed'),
  refundRequested('refund_requested'),
  refundApproved('refund_approved'),
  refundRejected('refund_rejected'),
  announcement('announcement'),
  review('review'),
  courseCompleted('course_completed'),
  certificateIssued('certificate_issued'),
  quizPassed('quiz_passed'),
  qaQuestion('qa_question'),
  qaAnswer('qa_answer'),
  modulePublished('module_published'),
  moduleAssignment('module_assignment'),
  moduleNote('module_note'),
  moduleResource('module_resource'),
  moduleAnnouncement('module_announcement'),
  moduleQuery('module_query'),
  coursePublished('course_published'),
  courseUnpublished('course_unpublished'),
  instructorApproved('instructor_approved'),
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
/// Types under no switch (welcome, enrollment, instructor status, reviews) are
/// account-critical one-offs and always push while `pushEnabled` is on. This
/// mirroring of the server's table is what lets the settings screen tell the
/// user *which* notifications a switch actually silences.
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
    'Payment confirmations and refund decisions',
    {
      NotificationType.transactionInitiated,
      NotificationType.transactionCompleted,
      NotificationType.refundRequested,
      NotificationType.refundApproved,
      NotificationType.refundRejected,
    },
  ),
  qaUpdates(
    'qaUpdates',
    'Q&A activity',
    'New questions and answers on your courses',
    {NotificationType.qaQuestion, NotificationType.qaAnswer},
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
