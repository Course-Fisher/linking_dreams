part of 'notification_cubit.dart';

enum NotificationStatus { initial, loading, success, failure }

/// App-wide notification state: the bell badge, the filtered list and the
/// paging cursor behind it.
class NotificationState {
  const NotificationState({
    this.status = NotificationStatus.initial,
    this.items = const [],
    this.unreadCount = 0,
    this.query = const NotificationQuery(),
    this.filters,
    this.page = 1,
    this.hasNextPage = false,
    this.isLoadingMore = false,
    this.isMarkingAll = false,
    this.failure,
    this.feedback,
    this.feedbackId = 0,
  });

  final NotificationStatus status;
  final List<NotificationModel> items;

  /// Drives the bell badge. Kept separate from `items` because the badge counts
  /// *all* unread notifications, not just the ones on the loaded pages.
  final int unreadCount;

  /// The filter the loaded pages were fetched with.
  final NotificationQuery query;

  /// Chip options from `GET /notifications/filters`; null until they load.
  final NotificationFilters? filters;

  final int page;
  final bool hasNextPage;
  final bool isLoadingMore;
  final bool isMarkingAll;
  final Failure? failure;

  /// Transient user-facing message (e.g. a failed "mark all read"), surfaced
  /// once via a [feedbackId]-gated listener so it isn't shown twice on rebuild.
  final String? feedback;
  final int feedbackId;

  bool get hasUnread => unreadCount > 0;

  /// The chip set to render: whatever the server suggested, falling back to the
  /// locally-known categories when `/filters` hasn't loaded or failed.
  NotificationFilters get filterOptions => (filters == null || filters!.isEmpty)
      ? NotificationFilters.fallback
      : filters!;

  NotificationState copyWith({
    NotificationStatus? status,
    List<NotificationModel>? items,
    int? unreadCount,
    NotificationQuery? query,
    NotificationFilters? filters,
    int? page,
    bool? hasNextPage,
    bool? isLoadingMore,
    bool? isMarkingAll,
    Failure? failure,
  }) {
    return NotificationState(
      status: status ?? this.status,
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      query: query ?? this.query,
      filters: filters ?? this.filters,
      page: page ?? this.page,
      hasNextPage: hasNextPage ?? this.hasNextPage,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isMarkingAll: isMarkingAll ?? this.isMarkingAll,
      failure: failure ?? this.failure,
      feedback: feedback,
      feedbackId: feedbackId,
    );
  }

  /// Returns a copy carrying a new one-shot [message] for the UI to surface.
  NotificationState withFeedback(String message) {
    return NotificationState(
      status: status,
      items: items,
      unreadCount: unreadCount,
      query: query,
      filters: filters,
      page: page,
      hasNextPage: hasNextPage,
      isLoadingMore: isLoadingMore,
      isMarkingAll: isMarkingAll,
      failure: failure,
      feedback: message,
      feedbackId: feedbackId + 1,
    );
  }
}
