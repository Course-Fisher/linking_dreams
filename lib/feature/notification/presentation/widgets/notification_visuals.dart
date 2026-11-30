import 'package:flutter/material.dart';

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
    NotificationType.transactionRejected => Icons.money_off_rounded,
    NotificationType.refundRequested => Icons.assignment_return_rounded,
    NotificationType.refundApproved => Icons.price_check_rounded,
    NotificationType.refundRejected => Icons.money_off_rounded,
    NotificationType.payoutReleased => Icons.account_balance_wallet_rounded,
    NotificationType.announcement ||
    NotificationType.moduleAnnouncement => Icons.campaign_rounded,
    NotificationType.review ||
    NotificationType.courseReviewSubmitted => Icons.star_rounded,
    NotificationType.courseReviewReply => Icons.reviews_rounded,
    NotificationType.courseCompleted => Icons.verified_rounded,
    NotificationType.certificateIssued => Icons.workspace_premium_rounded,
    NotificationType.quizPassed => Icons.quiz_rounded,
    NotificationType.qaQuestion => Icons.help_outline_rounded,
    NotificationType.qaAnswer ||
    NotificationType.moduleQuery => Icons.forum_rounded,
    NotificationType.forumReply ||
    NotificationType.forumThread => Icons.chat_bubble_outline_rounded,
    NotificationType.chatMessage => Icons.chat_rounded,
    NotificationType.forumReported => Icons.flag_rounded,
    NotificationType.forumModerated => Icons.gavel_rounded,
    NotificationType.modulePublished ||
    NotificationType.coursePublished => Icons.play_circle_rounded,
    NotificationType.courseUnpublished => Icons.pause_circle_rounded,
    NotificationType.courseRejected => Icons.error_outline_rounded,
    NotificationType.moduleAssignment ||
    NotificationType.moduleAssignmentSubmitted => Icons.assignment_rounded,
    NotificationType.assignmentGraded => Icons.grading_rounded,
    NotificationType.moduleNote => Icons.sticky_note_2_rounded,
    NotificationType.moduleResource => Icons.folder_rounded,
    // The live-class pair: a class about to start, and one called off.
    NotificationType.classReminder => Icons.alarm_rounded,
    NotificationType.classCancelled => Icons.event_busy_rounded,
    NotificationType.classRescheduled => Icons.update_rounded,
    NotificationType.classStarted => Icons.sensors_rounded,
    NotificationType.studentCheckedIn => Icons.how_to_reg_rounded,
    NotificationType.promotion ||
    NotificationType.offerResponded => Icons.local_offer_rounded,
    NotificationType.instructorApplication ||
    NotificationType.instructorApproved => Icons.badge_rounded,
    NotificationType.unknown => Icons.notifications_rounded,
  };

  Color tint(BuildContext context) {
    final colors = context.colors;
    return switch (this) {
      NotificationType.transactionCompleted ||
      NotificationType.refundApproved ||
      NotificationType.payoutReleased => AppColors.successColor(context),
      // The two things a student needs to notice at a glance in a long list:
      // money that didn't come back, and a class that isn't happening.
      NotificationType.transactionRejected ||
      NotificationType.refundRejected ||
      NotificationType.classCancelled ||
      NotificationType.courseRejected => colors.error,
      NotificationType.transactionInitiated ||
      NotificationType.refundRequested ||
      NotificationType.classReminder ||
      NotificationType.classRescheduled => AppColors.ratingText,
      NotificationType.review ||
      NotificationType.courseReviewSubmitted ||
      NotificationType.courseReviewReply ||
      NotificationType.qaQuestion ||
      NotificationType.qaAnswer ||
      NotificationType.moduleQuery ||
      NotificationType.forumReply ||
      NotificationType.forumThread => AppColors.ratingStar,
      NotificationType.welcome ||
      NotificationType.instructorApplication ||
      NotificationType.instructorApproved ||
      NotificationType.forumReported ||
      NotificationType.forumModerated ||
      NotificationType.studentCheckedIn ||
      NotificationType.unknown => colors.onSurfaceVariant,
      _ => colors.primary,
    };
  }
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
