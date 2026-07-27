import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

/// Icon + accent colour for each notification type, so a glance at the list
/// reads as "money / course / social / account" before any text is parsed.
///
/// The palette stays inside the app's tokens: pink primary for course progress
/// and rewards, the semantic success/error greens and reds for money, the
/// warm rating amber for social activity, and neutral onSurfaceVariant for
/// account chatter.
extension NotificationVisuals on NotificationType {
  IconData get icon => switch (this) {
    NotificationType.welcome => Icons.waving_hand_rounded,
    NotificationType.enrollment => Icons.school_rounded,
    NotificationType.transactionInitiated => Icons.hourglass_top_rounded,
    NotificationType.transactionCompleted => Icons.receipt_long_rounded,
    NotificationType.refundRequested => Icons.assignment_return_rounded,
    NotificationType.refundApproved => Icons.price_check_rounded,
    NotificationType.refundRejected => Icons.money_off_rounded,
    NotificationType.announcement ||
    NotificationType.moduleAnnouncement => Icons.campaign_rounded,
    NotificationType.review => Icons.star_rounded,
    NotificationType.courseCompleted => Icons.verified_rounded,
    NotificationType.certificateIssued => Icons.workspace_premium_rounded,
    NotificationType.quizPassed => Icons.quiz_rounded,
    NotificationType.qaQuestion => Icons.help_outline_rounded,
    NotificationType.qaAnswer ||
    NotificationType.moduleQuery => Icons.forum_rounded,
    NotificationType.modulePublished ||
    NotificationType.coursePublished => Icons.play_circle_rounded,
    NotificationType.courseUnpublished => Icons.pause_circle_rounded,
    NotificationType.moduleAssignment => Icons.assignment_rounded,
    NotificationType.moduleNote => Icons.sticky_note_2_rounded,
    NotificationType.moduleResource => Icons.folder_rounded,
    NotificationType.instructorApproved => Icons.badge_rounded,
    NotificationType.unknown => Icons.notifications_rounded,
  };

  Color tint(BuildContext context) {
    final colors = context.colors;
    return switch (this) {
      NotificationType.transactionCompleted ||
      NotificationType.refundApproved => AppColors.successColor(context),
      NotificationType.refundRejected => colors.error,
      NotificationType.transactionInitiated ||
      NotificationType.refundRequested => AppColors.ratingText,
      NotificationType.review ||
      NotificationType.qaQuestion ||
      NotificationType.qaAnswer ||
      NotificationType.moduleQuery => AppColors.ratingStar,
      NotificationType.welcome ||
      NotificationType.instructorApproved ||
      NotificationType.unknown => colors.onSurfaceVariant,
      _ => colors.primary,
    };
  }

  /// Whether tapping a notification of this type can open something. Types the
  /// student app has no destination for (payments, Q&A threads, account
  /// notices) just mark themselves read.
  bool get isDeepLinkable => switch (this) {
    NotificationType.enrollment ||
    NotificationType.announcement ||
    NotificationType.review ||
    NotificationType.courseCompleted ||
    NotificationType.certificateIssued ||
    NotificationType.quizPassed ||
    NotificationType.coursePublished ||
    NotificationType.courseUnpublished ||
    NotificationType.modulePublished ||
    NotificationType.moduleAssignment ||
    NotificationType.moduleNote ||
    NotificationType.moduleResource ||
    NotificationType.moduleAnnouncement => true,
    _ => false,
  };
}

/// Opens whatever a notification points at, using `relatedId` interpreted
/// through `type` (a `certificate_issued` carries the course id, a
/// `transaction_completed` the transaction id, and so on).
///
/// Only course-shaped notifications have a screen to land on today; the rest
/// are no-ops here and are handled by the caller marking them read.
void openNotificationTarget(
  BuildContext context,
  NotificationModel notification,
) {
  final relatedId = notification.relatedId;
  if (relatedId == null || !notification.type.isDeepLinkable) return;
  context.pushNamed(
    AppRoutes.courseDetail,
    pathParameters: {'id': '$relatedId'},
  );
}

/// Compact age label for a list row: "now", "5m", "3h", "2d", then a date.
String notificationAge(DateTime createdAt) {
  final difference = DateTime.now().difference(createdAt);
  if (difference.inMinutes < 1) return 'now';
  if (difference.inMinutes < 60) return '${difference.inMinutes}m';
  if (difference.inHours < 24) return '${difference.inHours}h';
  if (difference.inDays < 7) return '${difference.inDays}d';
  return createdAt.mmmdd;
}

/// The section a notification belongs to in the date-grouped list.
enum NotificationDateGroup {
  today('Today'),
  yesterday('Yesterday'),
  thisWeek('This week'),
  earlier('Earlier');

  const NotificationDateGroup(this.label);

  final String label;

  /// Grouped by *calendar* day, not elapsed hours — something posted at 11pm
  /// last night should read "Yesterday" at 1am, not "Today".
  static NotificationDateGroup of(DateTime createdAt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(createdAt.year, createdAt.month, createdAt.day);
    final daysAgo = today.difference(day).inDays;
    if (daysAgo <= 0) return NotificationDateGroup.today;
    if (daysAgo == 1) return NotificationDateGroup.yesterday;
    if (daysAgo < 7) return NotificationDateGroup.thisWeek;
    return NotificationDateGroup.earlier;
  }
}
