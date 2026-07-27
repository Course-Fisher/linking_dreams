import 'package:flutter/material.dart';

/// The kind of forum thread. Drives the badge colour/icon and the composer.
enum ForumThreadType {
  question,
  discussion,
  announcement;

  static ForumThreadType fromJson(Object? raw) {
    return switch (raw?.toString().toLowerCase()) {
      'question' => ForumThreadType.question,
      'announcement' => ForumThreadType.announcement,
      _ => ForumThreadType.discussion,
    };
  }

  String get apiValue => name;

  String get label => switch (this) {
    ForumThreadType.question => 'Question',
    ForumThreadType.discussion => 'Discussion',
    ForumThreadType.announcement => 'Announcement',
  };

  IconData get icon => switch (this) {
    ForumThreadType.question => Icons.help_outline_rounded,
    ForumThreadType.discussion => Icons.forum_outlined,
    ForumThreadType.announcement => Icons.campaign_outlined,
  };
}

/// Server-side ordering for the thread list.
enum ForumSort {
  latest,
  top,
  unanswered;

  String get apiValue => name;

  String get label => switch (this) {
    ForumSort.latest => 'Latest',
    ForumSort.top => 'Top',
    ForumSort.unanswered => 'Unanswered',
  };
}

/// The reason attached to a report (`POST …/report`).
enum ForumReportReason {
  spam,
  abuse,
  offTopic,
  other;

  String get apiValue => switch (this) {
    ForumReportReason.offTopic => 'off_topic',
    _ => name,
  };

  String get label => switch (this) {
    ForumReportReason.spam => 'Spam',
    ForumReportReason.abuse => 'Abuse or harassment',
    ForumReportReason.offTopic => 'Off topic',
    ForumReportReason.other => 'Something else',
  };
}
